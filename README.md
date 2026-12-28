# Rails App Template

Create a new, ready-to-work Rails application with one command, **entirely in Docker**: an API, a classic
server-rendered app (Hotwire + Tailwind), or a Rails API with a React + Vite frontend. You answer a few questions;
the result is a project with Docker Compose, a Makefile, tests, linting, CI and documentation, on the latest stable
versions of Ruby, Rails, Node and the frontend tools.

**Nothing is installed on your computer** except Docker: Ruby, Rails, Node and the databases run in containers.

---

## Contents

- [Requirements](#requirements)
- [Quick start (also on a new computer)](#quick-start-also-on-a-new-computer)
- [What `./new-app` does, step by step](#what-new-app-does-step-by-step)
- [The questions explained](#the-questions-explained)
- [What you get](#what-you-get)
- [Working with the generated app](#working-with-the-generated-app)
  - [CI and Dependabot on GitHub](#ci-and-dependabot-on-github)
- [Running without questions (scripts, tests)](#running-without-questions-scripts-tests)
- [Versions](#versions)
- [Troubleshooting](#troubleshooting)
- [Known limitations](#known-limitations)
- [Files in this repository](#files-in-this-repository)

---

## Requirements

| Tool | Why |
|---|---|
| **Docker** with Docker Compose v2 (OrbStack, Docker Desktop, or Docker Engine on Linux) | Everything runs in containers |
| **git** | Clone this repository; every new app gets its own git repository and first commit |
| **bash** and **make** | `./new-app` is a bash script; the generated app is driven by `make` |

No Ruby, Rails, Node or database is needed on your computer. (On macOS, git and make come with the Xcode Command
Line Tools: `xcode-select --install`.)

---

## Quick start (also on a new computer)

```sh
git clone <this-repo-url> rails-template
cd rails-template

./new-app ~/code/my_app        # answer the questions (arrow keys + Enter)

cd ~/code/my_app
make up-d                      # creates .env, starts everything, waits until ready, prints the URLs
make test-smoke                # quick check: smoke tests, 0 failures
```

The first run of `./new-app` builds the bootstrap image and takes a few minutes; later runs reuse it.
`./new-app my_app` creates the app in the current directory; `./new-app` without arguments asks for the name.

App names: lowercase letters, numbers and underscores, starting with a letter (`my_shop`, `shop_api`).

To start an existing generated app on another computer: `git clone <app-repo>`, `cd` into it, `make up-d`.

---

## What `./new-app` does, step by step

1. **Checks Docker** is installed and running.
2. **Checks the name and directory**: valid name, the parent directory exists (offers to create it), the app
   directory does not exist yet.
3. **Builds the bootstrap image** (`bootstrap/Dockerfile`: Ruby, Node, Rails, tty-prompt) or reuses it.
4. **Asks the questions that decide the `rails new` flags** (inside the container): app type, database, base image
   of the development container. Then shows a summary: *Proceed*, *Start over* or *Cancel*.
5. **Runs `rails new`** with the right flags and `rails_template.rb`. The template asks the remaining questions
   (optional gems, and frontend packages for an SPA), shows a configuration summary and asks to proceed.
6. **The template sets up the project**: gems, RSpec, RuboCop, Docker files, Makefile, `.env.example`, CI, health
   endpoint, smoke tests, `DEVELOPMENT.md` (see [What you get](#what-you-get)).
7. **Checks the result**: key files exist for the chosen type, the app boots and loads (`zeitwerk:check`). If
   anything is missing, it stops with an error instead of leaving a broken app.
8. **Makes the first git commit** with your git name and email, and gives the files to your user.

Nothing is started yet; `make up-d` in the new app does that.

---

## The questions explained

### 1. What type of application?

Where the user interface (HTML) lives and who builds it.

| Choice | What it is | Node | Choose it for |
|---|---|---|---|
| **API Only** | Rails returns **JSON only**, no pages (`rails new --api`: lighter Rails, no views/cookies/assets). CORS is set up. The interface is a separate project (web app, mobile app, other shops). | no | A backend that serves one or more frontends, e.g. an API for several shops |
| **Monolith (Rails-native frontend)** | Rails renders the HTML pages itself. Interactivity with **Hotwire** (Turbo: page parts update without reloads; Stimulus: small JS controllers) and styling with **Tailwind**. One project, the classic Rails way. | no | Web apps, admin panels, shops with server-rendered pages; fastest to build |
| **SPA (React + Vite frontend)** | Rails is an API; the interface is a **React + TypeScript** app in `app/javascript/src` running in the browser. In development, **Vite** runs in its own container with hot reload and forwards `/api` to Rails. | yes | Very interactive interfaces (dashboards, editors) or when you want React |

In short: API Only = no HTML here; Monolith = HTML from Rails; SPA = HTML from React in the browser.

### 2. Which database?

| Choice | Notes |
|---|---|
| **PostgreSQL** (recommended) | The Rails standard: JSON columns, full-text search, UUIDs. Image `postgres:19`. |
| **MySQL** | Widely used. Image `mysql:9.7` (LTS). The app connects as root (local development). |
| **SQLite** | No database server, files in `storage/` (Rails' default, not in git). For prototypes; not for production with many users. |

### 3. Which base image for the development container?

The Linux base of the **development** image (`Dockerfile.dev`), where `web`, `sidekiq` and the tests run.
**The production `Dockerfile` always uses `slim`**, whatever you choose here.

| Choice | Dev image size | Notes |
|---|---|---|
| **slim** (recommended) | ~0.9 GB | Debian with only what the app needs. Compatible with all gems. |
| **full** | ~1.4 GB | Debian with many tools preinstalled: handy for poking around in the container, slower to build. |

(Sizes measured for a generated app, including build tools and gems. Alpine is not offered: it did not start out of
the box and its dev image was bigger than slim's.)

### 4. Summary: Proceed / Start over / Cancel

*Start over* asks questions 1–3 again without restarting the script.

### 5. Frontend packages (SPA only)

React, Vite, TypeScript, Tailwind and ESLint are always included. Optional:

| Package | What it does |
|---|---|
| **TanStack Query** | Server state: caches API requests, refetches, loading/error states (instead of `useEffect` + `fetch`). |
| **Zustand** | Small client state store (UI state, auth, toasts). Adds an example toast store. |
| **React Hook Form + Zod** | Forms with few re-renders + schema validation with TypeScript types. Adds an example schema. |
| **Radix UI Themes** | Accessible ready-made components (Button, Dialog, Dropdown, ...). |
| **MSW** | Mocks HTTP requests: test or build the frontend without a real backend. |
| **Vitest + Testing Library** | Frontend unit tests that render components like a user would; adds smoke tests and `make frontend-test`. |
| **Husky** | Git hook: lint + format the staged JS/TS files before every commit (lint-staged). |
| **Prettier** | Formats JS/TS/CSS/JSON in `app/javascript` (`npm run format`, checked in CI). |

Then **"Vite dev server port"**: a number between 1024 and 65535; press Enter to keep **3036**. (If the port is taken
later, `make` moves it to the next free one anyway.)

### 6. Backend gems (all app types)

| Gem | What it does |
|---|---|
| **Ransack** | Search and sort from URL params, e.g. `?q[name_cont]=john`. Good for admin panels and API filters. |
| **Kaminari** | Pagination: `Model.page(1).per(25)`. Adds an initializer (25 per page, max 100). |
| **Devise** | Authentication: sign up, log in, password reset, confirmation. Runs `devise:install`; create the model yourself with `bin/rails generate devise User`. |
| **jsonapi-serializer** | JSON:API responses: choose which attributes and relations are exposed. |
| **Sidekiq** | Background jobs on Redis with a web UI. Replaces Solid Queue as the Active Job backend and adds `sidekiq` + `redis` services. |

Then the template shows a **configuration summary** and asks *Proceed with this configuration?*

---

## What you get

Every generated app has:

| Area | Included |
|---|---|
| **Docker** | `Dockerfile.dev` and `docker-compose.yml` (db, web, test; tailwind for a monolith; vite for an SPA; sidekiq + redis if chosen), healthchecks; production `Dockerfile` (multi-stage, jemalloc, Thruster) |
| **Local setup** | `make up-d` creates `.env` with random passwords; ports bound to 127.0.0.1 and taken from `.env`; a busy port moves to the next free one (`bin/docker-env`) |
| **Testing** | RSpec, FactoryBot, Faker, Shoulda Matchers, DatabaseCleaner, WebMock; smoke tests (`spec/smoke/`: Rails, database, `/health`, FactoryBot). **Monolith:** a frontend smoke test (importmap with Turbo + Stimulus, built Tailwind CSS, every linked asset served). **SPA:** Vitest smoke tests (when chosen) and the production build (`make frontend-build`) |
| **Code quality** | RuboCop with the Rails default style (omakase) + RSpec/FactoryBot cops; a fresh app has 0 offenses |
| **Security** | Brakeman, Bundler Audit (`make audit`, clean on a fresh app), strong_migrations; SPA: `npm audit --omit=dev` in CI |
| **CI** | GitHub Actions (`.github/workflows/ci.yml`, checked for valid YAML when the app is created), on every push and pull request to `main`/`develop`, **daily at 05:00 UTC** and on demand ("Run workflow"): Bundler Audit + Brakeman, RuboCop, RSpec; for an SPA also `npm audit`, ESLint, `npm run build`, Prettier and Vitest (when chosen) |
| **Dependabot** | `.github/dependabot.yml`: weekly update pull requests for gems, npm packages (SPA), GitHub Actions and Docker images; minor and patch updates grouped into one PR per ecosystem. CI checks every PR. See [CI and Dependabot on GitHub](#ci-and-dependabot-on-github) |
| **Health** | `GET /health` (JSON) and Rails' `GET /up` |
| **JSON API** (API and SPA) | `/api/v1` with `Api::V1::BaseController` (JSON only, no sessions/CSRF) and one error format, `{"error": {"code", "message", "details"}}`: 404 not found, 400 missing parameter, 422 validation errors, JSON 404 for unknown `/api/v1` paths; example `GET /api/v1/status`; request and controller specs. New endpoint: `make rails ARGS="generate controller api/v1/products index --parent=Api::V1::BaseController"` |
| **Docs** | `README.md` (overview, quick start) and `DEVELOPMENT.md` (how to run, test and work with the app in Docker) |
| **AI agents** | `AGENTS.md` (in git): project instructions for AI coding agents (Codex, Cursor, Copilot, ...); `CLAUDE.md` imports it with `@AGENTS.md` for Claude Code. Working notes `docs/plan.md`, `phases.md`, `decisions.md`, `session_log.md` are local (git-ignored); their initial state is in `docs/templates/` and `make` recreates missing ones |
| **Deploy** | Kamal config (`config/deploy.yml`, needs your server details); `make kamal ARGS="deploy"` runs Kamal in its official Docker image, no Ruby needed |

---

## Working with the generated app

All commands run in Docker through `make` (run `make help` in the app for the full list):

| Command | What it does |
|---|---|
| `make up-d` | Start everything in the background, wait until ready, print the URLs |
| `make up` / `make down` | Start in the foreground / stop (data is kept) |
| `make urls` | Print the current local URLs |
| `make setup` | Create, migrate and seed the database (safe to re-run) |
| `make test` / `make test-smoke` | All RSpec tests / smoke tests only |
| `make lint` / `make lint-fix` | RuboCop / with safe auto-fix |
| `make audit` | Brakeman + Bundler Audit |
| `make console` / `make db-console` / `make shell` | Rails console / database console / bash in the web container |
| `make migrate` / `make rollback` / `make routes` / `make logs` | The usual Rails tasks and logs |
| `make rails ARGS="..."` / `make bundle ARGS="..."` | Any Rails or Bundler command, e.g. `make rails ARGS="generate model Post title:string"`, `make bundle ARGS="add pundit"`. Generated files are RuboCop-autocorrected, so `make lint` stays clean |
| `make npm ARGS="..."` (SPA) | Any npm command, e.g. `make npm ARGS="install dayjs"` |
| `make kamal ARGS="..."` | Kamal deploy commands (`setup`, `deploy`, `app logs -f`, ...): see `DEVELOPMENT.md` in the app |
| `make frontend-test` / `make frontend-lint` / `make frontend-build` (SPA) | Vitest once / ESLint / TypeScript check + Vite production build |
| `make down-v` | Stop and **delete the volumes** (database included) |

**Ports and `.env`:** `.env` is created on the first `make` command from `.env.example`, with random passwords.
Host ports (`APP_PORT`, `DB_PORT`, `REDIS_PORT`, `VITE_PORT`) are bound to 127.0.0.1. If one is in use (for example
by another project), the next free one is chosen and saved in `.env`, so several apps can run at the same time.
`.env` is not in git; `.env.example` is (on a new computer `make` creates `.env` from it).

> The database keeps the password it was created with. If `.env` is gone but the database volume still exists,
> `make` does not create a new `.env` (its new password would not match): it stops and tells you to restore the old
> `.env`, or to run `make down-v` (deletes the database; works without `.env`) and then `make up-d`.

### CI and Dependabot on GitHub

Push the app to a GitHub repository and both work without further setup:

- **CI** runs on every push and pull request to `main`/`develop`, every day at 05:00 UTC (so a new security advisory
  is noticed even when nobody pushes) and from the **Actions → CI → Run workflow** button.
- **Dependabot version updates** open pull requests once a week (`.github/dependabot.yml`). Merge them when CI is green.
- **Dependabot security updates** (a pull request as soon as one of your dependencies has an advisory) are switched on
  in the repository: **Settings → Code security → Dependabot security updates**. No file is needed for them.

---

## Running without questions (scripts, tests)

Without a terminal, every question must be answered with an environment variable; a missing answer stops the run
and names the variable.

```sh
TEMPLATE_APP_TYPE="API Only" TEMPLATE_DB=PostgreSQL TEMPLATE_DEFAULTS=yes ./new-app ~/code/my_api
```

| Variable | Values |
|---|---|
| `TEMPLATE_APP_TYPE` | `API Only` · `Monolith (Rails-native frontend)` · `SPA (React + Vite frontend)` |
| `TEMPLATE_DB` | `PostgreSQL` · `MySQL` · `SQLite` |
| `TEMPLATE_DOCKER_BASE` | `slim` · `full` |
| `TEMPLATE_RANSACK`, `TEMPLATE_KAMINARI`, `TEMPLATE_DEVISE`, `TEMPLATE_JSONAPI_SERIALIZER`, `TEMPLATE_SIDEKIQ` | `yes` · `no` |
| `TEMPLATE_REACT_QUERY`, `TEMPLATE_ZUSTAND`, `TEMPLATE_HOOK_FORM`, `TEMPLATE_RADIX`, `TEMPLATE_MSW`, `TEMPLATE_VITEST`, `TEMPLATE_HUSKY`, `TEMPLATE_PRETTIER` (SPA) | `yes` · `no` |
| `TEMPLATE_VITE_PORT` (SPA) | Vite port: a number between 1024 and 65535, default `3036` |
| `TEMPLATE_CONFIRM` | `yes` to proceed without asking, `no` to stop after the summary |
| `TEMPLATE_DEFAULTS` | `yes`: use the default for every question that is not set (first choice / "yes") |

---

## Versions

New projects start on the newest versions (decisions D-014, D-016):

| What | How it is chosen | Today (2026-12-29) |
|---|---|---|
| Ruby, Rails | latest stable, when `./new-app` runs (the bootstrap image is refreshed once a day) | Ruby 4.1.0, Rails 8.1.4.1 |
| Node.js | latest LTS, same way | 26.15.1 |
| PostgreSQL / MySQL / Redis | major tag set in the template (`SERVICE_IMAGES`); apps get patch releases, never a new major on their own | 19 / 9.7 LTS / 8 |
| npm packages (SPA) | newest release within the major set in the template (`NPM_VERSIONS`) | Vite 8, React 19, React Router 8, Tailwind 4, ESLint 10, Vitest 5, ... |
| TypeScript | stays on 6.0 until typescript-eslint supports 7 | 6.0 |
| image_processing (Active Storage) | 2.x with ruby-vips (the 1.x that Rails generates has critical advisories) | 2.x |

A generated app records the exact versions it was created with (Ruby and Node image tags, `Gemfile.lock`,
`package-lock.json`), so it stays reproducible.

**Maintaining the template:** `make versions` (in this repository) lists the latest releases next to the versions in
the template and flags new majors. Adopt a new major in the versions block at the top of `rails_template.rb` after
`make test-template` passes.

**Testing the template:** `make test-template` generates an API, a Monolith and an SPA app and checks each one
(start, `/health`, `/api/v1/status`, tests, lint, audit, a clean `git status`; for the SPA also the Vite proxy, CORS,
frontend lint, Vitest and the build), then prints a PASS/FAIL table. It takes about 30-45 minutes.
`make test-template ONLY="spa"` runs some variants only (`api monolith spa mysql sqlite`). Containers, volumes and
images are removed at the end; the apps and logs stay in `tmp/template-test/` until `make test-template-clean`.

---

## Troubleshooting

| Problem | What to do |
|---|---|
| "Docker is not running" | Start OrbStack / Docker Desktop and run `./new-app` again. |
| The first `./new-app` takes long | It builds the bootstrap image once (a few minutes). |
| "... already exists" | Choose another name or delete the old directory. |
| "No terminal to ask ..." | You ran it without a terminal: set the `TEMPLATE_*` variable it names, or `TEMPLATE_DEFAULTS=yes`. |
| "Setup is incomplete, missing: ..." | An install step failed: the reason is in the output above. |
| A port is already in use | Nothing to do: `make` picks the next free port; `make urls` shows it. |
| "There is no .env, but the database volume ... still exists" | Restore the old `.env`, or `make down-v` (deletes the database), then `make up-d`. |
| `make test` fails after a scaffold with `references` | The generated view specs use `post: nil`; fill in the association (an rspec-rails limitation). |

---

## Known limitations

- `make kamal` was checked (`version`, `config`, SSH agent and Docker reachable) but not with a real deploy yet.
  Load your SSH key with `ssh-add` before deploying.
- A scaffold with `references` (e.g. `post:references`) generates view specs with `post: nil` that fail until you
  fill in the association (rspec-rails).
- Ruby 4.x can print warnings from gems in the test output, e.g. "method redefined" (devise/warden, turbo-rails) or
  from capybara and Action View. They come from upstream and do not affect the results.
- If you delete a generated app and create a new one with the same name, Docker reuses the old app's images: run
  `make build` once in the new app (or remove the old `<name>-*` images first).
- `npm audit` in an SPA reports moderate issues in the ESLint toolchain (development only; production dependencies:
  0, which is what CI checks).
- The SPA production build warns about a chunk larger than 500 kB when TanStack Query devtools are included.
- The CI workflow was checked as YAML and its steps were run locally, but not with actionlint or on GitHub yet.

---

## Files in this repository

| File | Purpose |
|---|---|
| `new-app` | Entry point (bash, on your computer): checks, builds the bootstrap image, runs the generator in Docker |
| `bootstrap/Dockerfile` | The bootstrap image: Ruby, Node.js, Rails, tty-prompt |
| `bootstrap/new_app.rb` | Runs in the container: the first questions and `rails new` |
| `rails_template.rb` | The Rails application template: the rest of the questions and the whole setup; versions block at the top |
| `Makefile`, `scripts/versions.rb` | `make versions`: latest releases next to the template's versions |
| `scripts/test_template.sh` | `make test-template`: generates apps and checks that they work |

## License

MIT
