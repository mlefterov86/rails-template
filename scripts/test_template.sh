#!/usr/bin/env bash
# =============================================================================
# scripts/test_template.sh — run by `make test-template`
# =============================================================================
# Generates apps with ./new-app (no questions: TEMPLATE_* answers) and checks that each one works:
# make up-d, /health, make test, make lint, make audit, git status clean after all commands; for an SPA
# also Vitest, ESLint, the production build, /api/v1/status through the Vite proxy and CORS from the
# Vite origin. Prints a PASS/FAIL table; exits 1 if anything failed.
#
#   make test-template                 # api, monolith, spa (PostgreSQL)
#   make test-template ONLY="spa"      # only some variants: api monolith spa mysql sqlite
#
# Apps go to tmp/template-test/<run>/ (git-ignored); at the end their containers, volumes and images are removed; the
# directories are kept (logs, inspection): `make test-template-clean` deletes them.
# Needs Docker and the internet (like ./new-app). Takes a while: ~5-15 min per variant.
# =============================================================================
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN_ID="$(date +%Y%m%d-%H%M%S)"
RUN_DIR="$REPO/tmp/template-test/$RUN_ID"
# Unique app names per run: the Docker project name (images, volumes) comes from the directory name, and a
# leftover image or volume from an earlier run would otherwise be reused (B40)
APP_PREFIX="t$(echo "$RUN_ID" | tr -d - | cut -c5-)"
ONLY="${ONLY:-api monolith spa}"
mkdir -p "$RUN_DIR"

results=()
failed=0

record() { # variant check status detail
  results+=("$(printf '%-9s %-28s %-4s %s' "$1" "$2" "$3" "$4")")
  if [ "$3" = "FAIL" ]; then failed=1; fi
}

# check VARIANT NAME COMMAND...: run a command, record PASS/FAIL, keep its output in the variant log
check() {
  local variant="$1" name="$2"; shift 2
  local log="$RUN_DIR/$variant.log"
  echo "== $name: $*" >>"$log"
  if "$@" >>"$log" 2>&1; then record "$variant" "$name" PASS ""; return 0; fi
  record "$variant" "$name" FAIL "see $log"; return 1
}

# The output of the last check, for a detail like "12 examples"
last_line_matching() { grep -E "$2" "$RUN_DIR/$1.log" | tail -1 | sed 's/\x1b\[[0-9;]*m//g' | sed 's/^ *//'; }

wait_for_url() { # url [expected code]
  local code
  for _ in $(seq 1 60); do
    code=$(curl -s -m 3 -o /dev/null -w '%{http_code}' "$1" || true)
    if [ "$code" = "${2:-200}" ]; then return 0; fi
    sleep 3
  done
  return 1
}

answers_for() { # variant -> TEMPLATE_* env assignments
  local common="TEMPLATE_DOCKER_BASE=slim TEMPLATE_CONFIRM=yes"
  case "$1" in
    api)      echo "$common TEMPLATE_APP_TYPE=API_Only TEMPLATE_DB=PostgreSQL TEMPLATE_DEFAULTS=yes" ;;
    monolith) echo "$common TEMPLATE_APP_TYPE=Monolith TEMPLATE_DB=PostgreSQL TEMPLATE_DEFAULTS=yes" ;;
    spa)      echo "$common TEMPLATE_APP_TYPE=SPA TEMPLATE_DB=PostgreSQL TEMPLATE_DEFAULTS=yes" ;;
    mysql)    echo "$common TEMPLATE_APP_TYPE=API_Only TEMPLATE_DB=MySQL TEMPLATE_DEFAULTS=yes" ;;
    sqlite)   echo "$common TEMPLATE_APP_TYPE=Monolith TEMPLATE_DB=SQLite TEMPLATE_DEFAULTS=yes" ;;
    *) return 1 ;;
  esac
}

app_type_label() {
  case "$1" in
    API_Only) echo "API Only" ;;
    Monolith) echo "Monolith (Rails-native frontend)" ;;
    SPA) echo "SPA (React + Vite frontend)" ;;
  esac
}

for variant in $ONLY; do
  if ! answers="$(answers_for "$variant")"; then
    record "$variant" "known variant" FAIL "use: api monolith spa mysql sqlite"; continue
  fi
  app="$RUN_DIR/${APP_PREFIX}_$variant"
  echo "▶ $variant: generating $app (log: $RUN_DIR/$variant.log)"

  # Turn "KEY=value ..." into an env call; the app type label has spaces
  env_args=()
  for pair in $answers; do
    key="${pair%%=*}"; value="${pair#*=}"
    if [ "$key" = TEMPLATE_APP_TYPE ]; then value="$(app_type_label "$value")"; fi
    env_args+=("$key=$value")
  done

  if ! check "$variant" "generate (./new-app)" env "${env_args[@]}" "$REPO/new-app" "$app"; then continue; fi
  is_spa=false; if [ -f "$app/vite.config.ts" ]; then is_spa=true; fi

  if check "$variant" "make up-d" make -C "$app" up-d; then
    app_port=$(sed -n 's/^APP_PORT=//p' "$app/.env")
    check "$variant" "/health" wait_for_url "http://localhost:$app_port/health"
    if [ -f "$app/app/controllers/api/v1/status_controller.rb" ]; then
      check "$variant" "/api/v1/status" wait_for_url "http://localhost:$app_port/api/v1/status"
    fi
    if $is_spa; then
      vite_port=$(sed -n 's/^VITE_PORT=//p' "$app/.env")
      check "$variant" "Vite dev server" wait_for_url "http://localhost:$vite_port/"
      check "$variant" "Vite proxy -> /api/v1/status" wait_for_url "http://localhost:$vite_port/api/v1/status"
      check "$variant" "CORS from the Vite origin" sh -c \
        "curl -s -m 5 -D - -o /dev/null -H 'Origin: http://localhost:$vite_port' http://localhost:$app_port/health | grep -qi '^access-control-allow-origin: http://localhost:$vite_port'"
    fi
  fi

  if check "$variant" "make test" make -C "$app" test; then
    record "$variant" "  examples" INFO "$(last_line_matching "$variant" 'examples,')"
  fi
  check "$variant" "make lint" make -C "$app" lint
  check "$variant" "make audit" make -C "$app" audit
  if $is_spa; then
    check "$variant" "make frontend-lint" make -C "$app" frontend-lint
    if grep -q '^frontend-test:' "$app/Makefile"; then
      check "$variant" "make frontend-test" make -C "$app" frontend-test
    fi
    check "$variant" "make frontend-build" make -C "$app" frontend-build
  fi
  check "$variant" "git status clean" sh -c "cd '$app' && test -z \"\$(git status --porcelain)\""

  # Remove containers, volumes and the images built for this app, test profile included (make down-v keeps images)
  (cd "$app" && DATABASE_PASSWORD="${DATABASE_PASSWORD:-unused}" docker compose --profile '*' down -v --rmi local) \
    >>"$RUN_DIR/$variant.log" 2>&1 || true
done

echo
echo "Template self-test: $RUN_DIR"
printf '%-9s %-28s %-4s %s\n' "VARIANT" "CHECK" "" "DETAIL"
for line in "${results[@]}"; do echo "$line"; done
echo
if [ "$failed" -eq 0 ]; then
  echo "All checks passed."
else
  echo "Some checks FAILED: see the logs above."
fi
echo "Apps and logs are kept in $RUN_DIR (make test-template-clean deletes tmp/template-test)."
exit "$failed"
