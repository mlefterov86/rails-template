# Rails Application Template

An interactive, production-ready Rails application template that scaffolds a fully configured project in minutes. Choose your app type, database, frontend stack, and optional gems through an arrow-key navigable menu — the template handles everything else.

## Why This Exists

Starting a new Rails project involves dozens of repetitive decisions and configurations:

- Setting up Docker for development
- Configuring RSpec instead of MiniTest
- Adding security gems (Brakeman, Bundler Audit, RuboCop)
- Wiring up a React/Vite frontend with TypeScript
- Creating proper `.gitattributes`, `.gitignore`, CI workflows
- Writing `database.yml` that works in both Docker and local environments
- Generating smoke tests to verify the setup works

This template automates all of that. One command, answer a few questions, and you have a fully working project with Docker, tests, CI, documentation, and best practices baked in.

## What You Get

Every generated project includes:

| Category | What's included |
|----------|----------------|
| **Testing** | RSpec, FactoryBot, Faker, Shoulda Matchers, DatabaseCleaner, WebMock + smoke tests that verify everything works |
| **Code Quality** | RuboCop + rubocop-rails + rubocop-rspec + rubocop-performance |
| **Security** | Brakeman (static analysis), Bundler Audit (CVE scanning) |
| **Docker** | Production multi-stage Dockerfile with jemalloc, Dockerfile.dev, docker-compose.yml with all services |
| **CI/CD** | GitHub Actions workflow (lint, audit, test), Dependabot config |
| **Deployment** | Kamal config with Thruster for HTTP caching |
| **Documentation** | `DEVELOPMENT.md` with Docker + local setup instructions, test commands, and more |
| **Version Management** | `.ruby-version`, `.node-version`, `.nvmrc`, `.tool-versions` for rbenv/rvm/asdf/mise/nvm/fnm |
| **Git** | `.gitattributes` (line endings, binary detection, linguist hints), `.gitignore`, initial commit |
| **Makefile** | Docker command shortcuts: `make setup`, `make test`, `make console`, etc. |
| **Health Check** | `GET /health` endpoint with controller + smoke test |
| **Environment** | `.env.example` with all variables, `dotenv-rails` for automatic loading |

## Quick Start

### Option 1: Ruby wrapper (recommended — arrow-key navigation)

```bash
ruby create_app.rb
```

### Option 2: Bash wrapper (numbered menus, no Ruby deps for the wrapper itself)

```bash
./create_app.sh
```

### Option 3: Direct template usage (advanced — you must pass correct flags manually)

```bash
rails new my_app -d postgresql --api -m rails_template.rb
rails new my_app -d postgresql --skip-hotwire --skip-javascript -m rails_template.rb
rails new my_app -d postgresql -m rails_template.rb
```

### With a custom directory

```bash
ruby create_app.rb
# When prompted for app name, enter a path:
#   App name or path: ~/projects/my_app
#   App name or path: clients/acme_api
```

### With app name as argument

```bash
ruby create_app.rb my_app
./create_app.sh my_app
```

## Interactive Setup Flow

The wrapper scripts ask questions **before** running `rails new`, so they can pass the correct flags automatically (e.g. `--api`, `--skip-hotwire`, `-d postgresql`).

### Step 1: App Name & Directory

```
App name or path (e.g. my_app, ~/projects/my_app): my_app
```

Accepts just a name (creates in current directory) or a full path. If the directory doesn't exist, it offers to create it.

### Step 2: Setup Mode

```
Where will you develop?
  1. Local only
     Gems and commands run directly on your machine.
  2. Docker only
     Everything runs in containers. Zero host dependencies.
  3. Both (local + Docker)
     Most flexible — run commands either way.
```

| Mode | Docker files generated | Makefile | npm install runs | Local commands work |
|------|:---:|:---:|:---:|:---:|
| Local only | No | No | Yes | Yes |
| Docker only | Yes | Yes | Yes | Via Docker |
| Both | Yes | Yes | Yes | Yes |

### Step 3: Docker Base Image (if Docker selected)

```
Which Docker base image for Ruby?
  1. slim    — Debian without extras (~200MB). Recommended.
  2. full    — Full Debian (~1GB). Everything pre-installed.
  3. alpine  — Alpine Linux (~60MB). Smallest, but may break native gems.
```

### Step 4: Application Type

```
What type of application?
  1. API Only
  2. Monolith (Rails-native frontend)
  3. SPA (React + Vite frontend)
```

| Type | What `rails new` gets | Frontend | CORS |
|------|----------------------|----------|------|
| **API Only** | `--api` | None | Enabled |
| **Monolith** | (default) | Hotwire + Turbo + Stimulus + Tailwind | Disabled |
| **SPA** | `--skip-hotwire --skip-javascript` | Vite + React + TypeScript + Tailwind v4 | Enabled |

### Step 5: Database

```
Which database?
  1. PostgreSQL  — Recommended. The Rails ecosystem standard.
  2. MySQL       — Solid performance, widely used.
  3. SQLite      — Zero config. Prototypes only.
```

Generates the correct `database.yml` that reads `DATABASE_HOST`, `DATABASE_USER`, `DATABASE_PASSWORD` from environment variables — works seamlessly in both Docker and local setups.

### Step 6: Frontend Packages (SPA mode only)

Each package is optional and clearly labelled with its ecosystem:

```
⚛️  (React) Include TanStack Query?          — server state + caching
⚛️  (React) Include Zustand?                  — client state management
⚛️  (React) Include React Hook Form + Zod?    — forms + validation
⚛️  (React) Include Radix UI Themes?          — accessible components
🧪 (React) Include MSW?                       — API mocking for tests
🧪 (React) Include Vitest + Testing Library?  — frontend unit tests
🔧 (React) Include Husky?                     — git hooks (lint on commit)
🔧 (React) Include Prettier?                  — code formatting
```

### Step 7: Backend Gems

```
💎 (Ruby) Include Ransack?             — search/filter from URL params
💎 (Ruby) Include Kaminari?            — pagination
💎 (Ruby) Include Devise?              — authentication
💎 (Ruby) Include jsonapi-serializer?  — JSON:API responses
💎 (Ruby) Include Sidekiq?             — background jobs (replaces solid_queue)
```

### Step 8: Summary & Confirmation

```
──────────────────────────────────────────────────────────────────────
  Summary
──────────────────────────────────────────────────────────────────────
  App name:     my_app
  Directory:    /Users/me/projects
  Setup mode:   Both (local + Docker)
  Docker base:  slim
  App type:     SPA (React + Vite frontend)
  Database:     PostgreSQL

  Command: rails new /Users/me/projects/my_app -d postgresql --skip-hotwire --skip-javascript -m rails_template.rb
──────────────────────────────────────────────────────────────────────

What would you like to do?
‣ Proceed — create the app
  Start over — re-pick options
  Cancel
```

If you made a mistake, choose **Start over** to re-answer all questions without restarting the script.

## Generated Project Structure

### API Only + PostgreSQL

```
my_app/
├── app/
│   └── controllers/
│       ├── application_controller.rb    # < ActionController::API
│       └── health_controller.rb         # GET /health endpoint
├── config/
│   ├── database.yml                     # ENV-based (works in Docker + local)
│   ├── initializers/
│   │   ├── cors.rb                      # CORS for API/SPA
│   │   ├── devise.rb                    # (if selected)
│   │   ├── kaminari.rb                  # (if selected)
│   │   ├── sidekiq.rb                   # (if selected)
│   │   └── filter_parameter_logging.rb
│   └── routes.rb                        # includes /health
├── spec/
│   ├── smoke/                           # Verify setup works
│   │   ├── rails_smoke_spec.rb          # Rails env, DB, /health
│   │   └── factory_bot_smoke_spec.rb    # FactoryBot + Faker
│   └── support/
│       ├── database_cleaner.rb
│       ├── factory_bot.rb
│       ├── shoulda_matchers.rb
│       └── webmock.rb
├── .github/workflows/ci.yml            # GitHub Actions
├── .env.example                         # All ENV vars with defaults
├── docker-compose.yml                   # db, web, test, (sidekiq, redis)
├── Dockerfile                           # Production multi-stage
├── Dockerfile.dev                       # Development
├── Makefile                             # Docker shortcuts
├── DEVELOPMENT.md                       # Full developer guide
├── .gitattributes                       # Line endings, binary detection
├── .rubocop.yml                         # RuboCop config
├── .ruby-version                        # rbenv/rvm
├── .tool-versions                       # asdf/mise
└── .rspec                               # --format documentation
```

### SPA mode adds:

```
├── app/javascript/
│   ├── index.html                       # Vite entry point
│   └── src/
│       ├── App.tsx                      # React router setup
│       ├── main.tsx                     # React entry (providers)
│       ├── styles/index.css             # Tailwind v4
│       ├── stores/toastStore.ts         # (Zustand, if selected)
│       ├── mocks/                       # (MSW, if selected)
│       ├── lib/schemas/                 # (Zod schemas, if selected)
│       └── tests/smoke/                 # Frontend smoke tests
│           ├── app.smoke.test.tsx
│           ├── env.smoke.test.ts
│           ├── msw.smoke.test.ts        # (if MSW selected)
│           └── zustand.smoke.test.ts    # (if Zustand selected)
├── vite.config.ts                       # Vite + Vitest config
├── tsconfig.json / tsconfig.app.json
├── tailwind.config.js
├── eslint.config.js
├── package.json
├── .prettierrc                          # (if Prettier selected)
├── .husky/pre-commit                    # (if Husky selected)
├── .node-version                        # fnm/volta/mise
└── .nvmrc                               # nvm
```

## After Setup

### Verify with Docker

```bash
cd my_app
cp .env.example .env
docker compose build
docker compose up -d

# Run smoke tests
docker compose run --rm web bash -c "RAILS_ENV=test bundle exec rails db:create db:migrate && bundle exec rspec spec/smoke/ --format documentation"

# Frontend tests (SPA only)
docker compose run --rm vite npm test -- --run src/tests/smoke/
```

### Verify locally

```bash
cd my_app
cp .env.example .env
# Edit .env if your local DB credentials differ

bundle install
npm install  # SPA/Monolith only

RAILS_ENV=test rails db:create db:migrate
bundle exec rspec spec/smoke/ --format documentation

npm test -- --run src/tests/smoke/  # SPA only
```

### Expected output (all green)

```
RSpec smoke test
  Rails environment
    is running in test mode
    has a valid Rails application
    can reach the database
  GET /health
    returns 200 OK
    returns JSON with status ok

FactoryBot smoke test
  loads FactoryBot syntax methods
  Faker generates non-empty strings

7 examples, 0 failures
```

```
 ✓ src/tests/smoke/env.smoke.test.ts (3 tests)
 ✓ src/tests/smoke/zustand.smoke.test.ts (3 tests)
 ✓ src/tests/smoke/app.smoke.test.tsx (3 tests)
 ✓ src/tests/smoke/msw.smoke.test.ts (2 tests)

 Test Files  4 passed (4)
      Tests  11 passed (11)
```

## Makefile Commands

When Docker is selected, a `Makefile` is generated with these shortcuts:

```
make help          Show all commands
make up            docker compose up
make up-d          docker compose up -d
make down          docker compose down
make down-v        Stop + remove volumes (full reset)
make build         Rebuild Docker images
make logs          Tail logs
make shell         Open bash in web container
make console       Rails console
make db-console    Database console (psql/mysql)
make setup         Create + migrate + seed DB
make migrate       Run pending migrations
make rollback      Rollback last migration
make seed          Run db/seeds.rb
make test          Run full RSpec suite
make test-smoke    Run smoke tests only
make lint          Run RuboCop
make lint-fix      Auto-fix RuboCop offenses
make audit         Run Brakeman + Bundler Audit
make routes        Print Rails routes
```

## Version Manager Support

The template detects your current Ruby and Node.js versions and generates:

| File | Read by | Contains |
|------|---------|----------|
| `.ruby-version` | rbenv, rvm, asdf, mise | `3.4.5` |
| `.node-version` | fnm, volta, mise | `22` (major) |
| `.nvmrc` | nvm | `22` (major) |
| `.tool-versions` | asdf, mise | `ruby 3.4.5` + `nodejs 22.12.0` (exact) |

When you `cd` into the project, your version manager auto-switches to the correct runtime.

## Environment Variables

Generated `.env.example` includes all variables with working defaults:

| Variable | Description | Default |
|----------|-------------|---------|
| `RAILS_ENV` | Rails environment | `development` |
| `SECRET_KEY_BASE` | Auto-generated secret for sessions/cookies | (128-char hex) |
| `DATABASE_HOST` | DB hostname | `localhost` (Docker: `db`) |
| `DATABASE_USER` | DB username | `postgres` / `root` |
| `DATABASE_PASSWORD` | DB password | `postgres` / `rootpassword` |
| `REDIS_URL` | Sidekiq Redis (if selected) | `redis://localhost:6379/0` |
| `ALLOWED_ORIGINS` | CORS origins (production) | `https://yourdomain.com` |
| `RAILS_MASTER_KEY` | Encrypted credentials key | (from `config/master.key`) |

`dotenv-rails` automatically loads `.env` in development and test environments.

## CI/CD

GitHub Actions workflow (`.github/workflows/ci.yml`) runs on push/PR to `main` and `develop`:

| Job | Steps |
|-----|-------|
| `ruby-tests` | bundler-audit → brakeman → rubocop → rspec |
| `frontend-tests` (SPA) | npm install → eslint → prettier check → vitest |

Database services (PostgreSQL/MySQL) are automatically configured in CI.

## Files Overview

| File | Purpose |
|------|---------|
| `rails_template.rb` | The Rails application template — can be used standalone with `rails new -m` |
| `create_app.rb` | Ruby wrapper — asks questions with arrow-key navigation (TTY::Prompt), builds the correct `rails new` command |
| `create_app.sh` | Bash wrapper — same functionality with numbered menus, no Ruby dependency for the wrapper itself |

Both wrappers pass answers to the template via environment variables (`TEMPLATE_SETUP_MODE`, `TEMPLATE_APP_TYPE`, etc.) so the template skips those prompts. Remaining questions (optional gems, frontend packages) are still asked interactively inside the template.

## Testing the Template Itself

This repo includes two levels of tests to ensure the template generates correct projects.

### Install test dependencies

```bash
cd rails-template
bundle install
```

### Unit tests (fast — <1 second)

Tests that **don't** run `rails new`. They verify:

- All Ruby files have valid syntax
- The Gemfile template generates correct content for every combination (API/SPA/Monolith, PG/MySQL/SQLite, with/without optional gems)

```bash
bundle exec rspec spec/unit/
```

### Integration tests (slow — ~2-3 minutes)

Tests that **actually run `rails new`** with the template in a temp directory, then verify the generated project has the correct files, configs, and structure.

Covers all 5 combinations:

| Test | App Type | Database |
|------|----------|----------|
| API + PostgreSQL | API Only | PostgreSQL |
| API + MySQL | API Only | MySQL |
| API + SQLite | API Only | SQLite |
| SPA + PostgreSQL | SPA | PostgreSQL |
| Monolith + PostgreSQL | Monolith | PostgreSQL |

Each test verifies: Gemfile content, database.yml, docker-compose.yml, Dockerfile, CI workflow, initializers, controllers, routes, smoke tests, version files, and more.

```bash
RUN_INTEGRATION=1 bundle exec rspec spec/integration/ --format documentation
```

Integration tests are **skipped by default** (they're slow). Set `RUN_INTEGRATION=1` to run them.

### Run all tests

```bash
# Unit only (default — fast)
bundle exec rspec

# Everything including integration
RUN_INTEGRATION=1 bundle exec rspec --format documentation
```

### What the tests cover

```
spec/
├── unit/
│   ├── syntax_spec.rb              # All .rb files parse without errors
│   └── gemfile_template_spec.rb    # Gemfile content for all app type + DB combos
└── integration/
    └── full_setup_spec.rb          # Real `rails new` for 5 combinations:
                                    #   API+PG, API+MySQL, API+SQLite,
                                    #   SPA+PG, Monolith+PG
```

### RuboCop (code style)

RuboCop is configured to lint only the spec files and project Gemfile. Template files (`rails_template.rb`, `template/*.rb`) and wrapper scripts (`create_app.rb`, `create_app.sh`) are excluded because they use Thor DSL and polyglot syntax that RuboCop can't parse.

```bash
bundle exec rubocop
```

Auto-fix safe offenses:

```bash
bundle exec rubocop -a
```

Auto-fix all offenses (review changes):

```bash
bundle exec rubocop -A
```

## Prerequisites

- **Ruby** (any recent version — detected automatically)
- **Rails** (`gem install rails`)
- **Node.js** (for SPA/Monolith — detected automatically)
- **Docker** (if Docker setup mode selected)

## License

MIT
