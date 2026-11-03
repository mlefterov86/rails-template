#!/usr/bin/env bash
# =============================================================================
# create_app.sh — Interactive wrapper for rails_template.rb
# =============================================================================
# Asks key questions BEFORE running `rails new` so it can pass the correct
# flags (--api, --skip-hotwire, -d postgresql, etc.) automatically.
#
# The answers are forwarded to the template via ENV vars so it skips those
# prompts and only asks about optional packages (frontend extras, backend gems).
#
# Usage:
#   ./create_app.sh
#   ./create_app.sh my_app_name
# =============================================================================

set -euo pipefail

# ── Resolve template path (same directory as this script) ────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE_PATH="${SCRIPT_DIR}/rails_template.rb"

if [[ ! -f "$TEMPLATE_PATH" ]]; then
  echo "❌ Template not found at: $TEMPLATE_PATH"
  exit 1
fi

# ── Colours ──────────────────────────────────────────────────────────────────
BOLD="\033[1m"
DIM="\033[2m"
YELLOW="\033[33m"
CYAN="\033[36m"
GREEN="\033[32m"
RED="\033[31m"
RESET="\033[0m"

# ── Helpers ──────────────────────────────────────────────────────────────────

# Print a numbered menu with descriptions and return the selected label.
# Usage: pick_option "Question?" "label1|desc1" "label2|desc2" ...
pick_option() {
  local question="$1"; shift
  local options=("$@")
  local count=${#options[@]}

  echo ""
  echo -e "${BOLD}${question}${RESET}"
  for i in "${!options[@]}"; do
    IFS='|' read -r label desc <<< "${options[$i]}"
    echo -e "  ${CYAN}$((i+1)).${RESET} ${label}"
    echo -e "     ${DIM}${desc}${RESET}"
  done

  while true; do
    read -rp "  Enter number (1-${count}): " choice
    if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= count )); then
      IFS='|' read -r label _ <<< "${options[$((choice-1))]}"
      echo -e "  → ${GREEN}${label}${RESET}"
      PICKED="$label"
      return
    fi
    echo -e "  ${RED}Invalid choice, try again.${RESET}"
  done
}

yes_no() {
  local question="$1"
  local desc="${2:-}"
  [[ -n "$desc" ]] && echo -e "  ${DIM}${desc}${RESET}"
  while true; do
    read -rp "  ${question} [y/n]: " answer
    answer=$(echo "$answer" | tr '[:upper:]' '[:lower:]')
    case "$answer" in
      y|yes) return 0 ;;
      n|no)  return 1 ;;
      *) echo -e "  ${RED}Please answer y or n.${RESET}" ;;
    esac
  done
}

# ── Check prerequisites ──────────────────────────────────────────────────────

if ! command -v ruby >/dev/null 2>&1; then
  echo -e "  ${RED}❌ Ruby is not installed.${RESET}"
  echo "  Install via: rbenv install / asdf install ruby / brew install ruby"
  exit 1
fi

if ! command -v rails >/dev/null 2>&1; then
  echo -e "  ${RED}❌ Rails not found. Install with: gem install rails${RESET}"
  exit 1
fi

RUBY_VER=$(ruby -e 'print RUBY_VERSION')
RAILS_VER=$(ruby -e 'require "rails/version"; print Rails::VERSION::STRING' 2>/dev/null || rails -v 2>/dev/null | sed 's/Rails //' || echo 'unknown')

# ── Banner ───────────────────────────────────────────────────────────────────

echo ""
echo "======================================================================"
echo -e "  ${BOLD}Rails App Creator${RESET}"
echo -e "  Ruby ${RUBY_VER} / Rails ${RAILS_VER}"
echo "======================================================================"

# ── App name or path ─────────────────────────────────────────────────────────

RAW_INPUT="${1:-}"
if [[ -z "$RAW_INPUT" ]]; then
  echo ""
  read -rp "  App name or path (e.g. my_app, ~/projects/my_app): " RAW_INPUT
  RAW_INPUT=$(echo "$RAW_INPUT" | xargs)  # strip whitespace
  if [[ -z "$RAW_INPUT" ]]; then
    echo -e "  ${RED}App name is required.${RESET}"
    exit 1
  fi
fi

# Split into directory + app name
if [[ "$RAW_INPUT" == *"/"* ]]; then
  TARGET_DIR=$(cd "$(dirname "$RAW_INPUT")" 2>/dev/null && pwd || echo "$(pwd)/$(dirname "$RAW_INPUT")")
  APP_NAME=$(basename "$RAW_INPUT")
else
  TARGET_DIR="$(pwd)"
  APP_NAME="$RAW_INPUT"
fi

# Validate app name
if [[ ! "$APP_NAME" =~ ^[a-z][a-z0-9_]*$ ]]; then
  echo -e "  ${RED}App name '${APP_NAME}' is invalid. Only lowercase letters, numbers, underscores. Must start with a letter.${RESET}"
  exit 1
fi

# Ensure target directory exists
if [[ ! -d "$TARGET_DIR" ]]; then
  if yes_no "Directory ${TARGET_DIR} does not exist. Create it?"; then
    mkdir -p "$TARGET_DIR"
    echo -e "  ${GREEN}Created ${TARGET_DIR}${RESET}"
  else
    echo -e "\n  ${RED}Cancelled.${RESET}"
    exit 0
  fi
fi

APP_PATH="${TARGET_DIR}/${APP_NAME}"
echo -e "  → ${GREEN}${APP_NAME}${RESET} in ${TARGET_DIR}"

# ── Configuration loop — allows "Start over" from the summary ────────────────

while true; do

  # ── Setup mode ─────────────────────────────────────────────────────────────

  pick_option "Where will you develop?" \
    "Local only|Gems and commands run directly on your machine. Faster iteration, requires Ruby + DB installed locally." \
    "Docker only|Everything runs in containers. Zero host deps — ideal for onboarding and CI. Generates a Makefile." \
    "Both (local + Docker)|Local dev with Docker for DB and services. Most flexible — run commands either way."
  SETUP_MODE="$PICKED"

  # ── Docker base image ──────────────────────────────────────────────────────

  DOCKER_BASE="slim"
  if [[ "$SETUP_MODE" == "Docker only" || "$SETUP_MODE" == "Both (local + Docker)" ]]; then
    pick_option "Which Docker base image for Ruby?" \
      "slim|Debian without extras (~200MB). Recommended — small image, no issues with native gems." \
      "full|Full Debian (~1GB). Everything pre-installed. Convenient for debugging, heavy for production." \
      "alpine|Alpine Linux (~60MB). Smallest, but musl libc can break native gems (pg, nokogiri). Avoid for production."
    DOCKER_BASE="$PICKED"
  fi

  # ── App type ───────────────────────────────────────────────────────────────

  pick_option "What type of application?" \
    "API Only|Rails backend only — pure JSON API, no frontend. Best for microservices or separate frontend repo." \
    "Monolith (Rails-native frontend)|Rails + Hotwire (Turbo + Stimulus) + Tailwind. Classic approach — server-rendered HTML." \
    "SPA (React + Vite frontend)|Rails API + separate React/TypeScript frontend served by Vite. Rich interactive UIs."
  APP_TYPE="$PICKED"

  # ── Database ───────────────────────────────────────────────────────────────

  pick_option "Which database?" \
    "PostgreSQL|Recommended. JSON columns, full-text search, UUID keys. The Rails standard." \
    "MySQL|Solid performance, widely used. Good if your team already knows it." \
    "SQLite|Zero config, single file. Prototypes and development only."
  DB_CHOICE="$PICKED"

  # ── Build rails new flags ──────────────────────────────────────────────────

  RAILS_FLAGS=()

  case "$DB_CHOICE" in
    PostgreSQL) RAILS_FLAGS+=("-d" "postgresql") ;;
    MySQL)      RAILS_FLAGS+=("-d" "mysql") ;;
    SQLite)     RAILS_FLAGS+=("-d" "sqlite3") ;;
  esac

  if [[ "$APP_TYPE" == "API Only" ]]; then
    RAILS_FLAGS+=("--api")
  fi

  if [[ "$APP_TYPE" == "Monolith (Rails-native frontend)" ]]; then
    RAILS_FLAGS+=("--css" "tailwind")
  fi

  if [[ "$APP_TYPE" == "SPA (React + Vite frontend)" ]]; then
    RAILS_FLAGS+=("--skip-hotwire" "--skip-javascript")
  fi

  RAILS_FLAGS+=("-m" "$TEMPLATE_PATH")

  # ── Summary ────────────────────────────────────────────────────────────────

  echo ""
  echo "──────────────────────────────────────────────────────────────────────"
  echo -e "  ${BOLD}Summary${RESET}"
  echo "──────────────────────────────────────────────────────────────────────"
  echo -e "  App name:     ${GREEN}${APP_NAME}${RESET}"
  [[ "$TARGET_DIR" != "$(pwd)" ]] && echo -e "  Directory:    ${TARGET_DIR}"
  echo -e "  Setup mode:   ${SETUP_MODE}"
  echo -e "  Docker base:  ${DOCKER_BASE}"
  echo -e "  App type:     ${APP_TYPE}"
  echo -e "  Database:     ${DB_CHOICE}"
  echo ""
  echo -e "  ${DIM}Command: rails new ${APP_PATH} ${RAILS_FLAGS[*]}${RESET}"
  echo "──────────────────────────────────────────────────────────────────────"

  pick_option "What would you like to do?" \
    "Proceed|Create the app with the configuration above" \
    "Start over|Re-pick all options from the beginning" \
    "Cancel|Exit without creating anything"

  case "$PICKED" in
    Proceed)
      break
      ;;
    "Start over")
      echo -e "\n  ${YELLOW}Starting over...${RESET}\n"
      continue
      ;;
    Cancel)
      echo -e "\n  ${RED}Cancelled.${RESET}"
      exit 0
      ;;
  esac

done

# ── Run rails new ────────────────────────────────────────────────────────────

echo ""
echo -e "  ${GREEN}Creating ${APP_NAME} in ${TARGET_DIR}...${RESET}"
echo ""

TEMPLATE_SETUP_MODE="$SETUP_MODE" \
TEMPLATE_DOCKER_BASE="$DOCKER_BASE" \
TEMPLATE_APP_TYPE="$APP_TYPE" \
TEMPLATE_DB="$DB_CHOICE" \
  rails new "$APP_PATH" "${RAILS_FLAGS[@]}"

echo ""
echo -e "  ${GREEN}✓ Done!${RESET} cd ${APP_PATH} && cat DEVELOPMENT.md"
