# =============================================================================
# Rails Application Template
# =============================================================================
# Usage (from the repo root; everything runs in Docker, see bootstrap/):
#   ./new-app ~/code/my_app
#
# Direct use inside the bootstrap image (the right `rails new` flags are needed):
#   rails new my_app -d postgresql --api -m rails_template.rb                          # API
#   rails new my_app -d postgresql --css tailwind -m rails_template.rb                 # Monolith
#   rails new my_app -d postgresql --skip-hotwire --skip-javascript -m rails_template.rb  # SPA
#
# This template supports three modes:
#   1. API Only          — Rails API + PostgreSQL/MySQL/SQLite
#   2. Monolith          — Rails + Tailwind + Turbo + Stimulus (Rails-native)
#   3. SPA               — Rails API + Vite + React + TypeScript + Tailwind v4
#
# Generated apps are developed in Docker only (decision D-005): docker-compose.yml +
# Makefile wrap every command; nothing is installed on the host.
#
# Ruby, Rails and Node versions are taken from the running runtime (the bootstrap image).
# =============================================================================

CURRENT_RUBY_VERSION  = RUBY_VERSION
CURRENT_RAILS_VERSION = Rails::VERSION::STRING

# ──────────────────────────────────────────────────────────────────────────────
# Versions — the one place to update them (decisions D-014, D-016)
# ──────────────────────────────────────────────────────────────────────────────
# - Ruby, Rails and Node.js are not here: they come from the bootstrap image, refreshed by ./new-app
#   (latest stable Ruby and Rails, latest Node.js LTS).
# - Services: major tags. Apps get the newest patch releases but never jump a major on their own
#   (a PostgreSQL major upgrade needs a data migration).
# - npm packages: "^major.minor" = the newest release within the major this template was tested with.
# `make versions` (in the template repo) shows the latest releases next to these.

SERVICE_IMAGES = {
  "PostgreSQL" => "postgres:19",
  "MySQL"      => "mysql:9.7", # MySQL LTS
  "Redis"      => "redis:8-alpine",
}.freeze

NPM_VERSIONS = {
  # React app (always)
  "react" => "^19.3.1", "react-dom" => "^19.3.1", "react-router" => "^8.5.1",
  "@vitejs/plugin-react" => "^6.2.1", "vite" => "^8.3.5",
  # TypeScript stays on 6.0: typescript-eslint supports TypeScript < 6.1 (decision D-009)
  "typescript" => "~6.0.3", "@types/react" => "^19.3.0", "@types/react-dom" => "^19.3.0",
  "tailwindcss" => "^4.3.4", "@tailwindcss/vite" => "^4.3.4",
  "eslint" => "^10.14.0", "@eslint/js" => "^10.0.1", "typescript-eslint" => "^8.72.1",
  "eslint-plugin-react-hooks" => "^7.1.1", "eslint-plugin-react-refresh" => "^0.5.7", "globals" => "^17.14.0",
  # Optional packages
  "@tanstack/react-query" => "^5.105.3", "@tanstack/react-query-devtools" => "^5.105.3",
  "zustand" => "^5.0.16",
  "react-hook-form" => "^7.91.0", "@hookform/resolvers" => "^7.0.1", "zod" => "^4.6.7",
  "@radix-ui/themes" => "^3.3.0",
  "vitest" => "^5.1.0", "@vitest/ui" => "^5.1.0", "@vitest/coverage-v8" => "^5.1.0",
  "@testing-library/react" => "^16.3.3", "@testing-library/dom" => "^10.4.2",
  "@testing-library/jest-dom" => "^8.0.0", "@testing-library/user-event" => "^14.6.8", "jsdom" => "^31.3.0",
  "msw" => "^3.0.3",
  "prettier" => "^3.9.10", "prettier-plugin-tailwindcss" => "^0.8.1",
  "husky" => "^9.1.7", "lint-staged" => "^17.6.0",
}.freeze

# ──────────────────────────────────────────────────────────────────────────────
# TTY::Prompt — arrow-key navigation
# ──────────────────────────────────────────────────────────────────────────────

# tty-prompt is in the bootstrap image; never install gems from the template
begin
  require "tty-prompt"
rescue LoadError
  say "\n  ✗ tty-prompt is missing. Run the template with ./new-app (bootstrap image), or gem install tty-prompt.", :red
  exit 1
end

PROMPT = TTY::Prompt.new(interrupt: :exit)

# ──────────────────────────────────────────────────────────────────────────────
# Helpers
# ──────────────────────────────────────────────────────────────────────────────

# Answers can also come from ENV, for non-interactive runs (tests, CI, scripts):
#   TEMPLATE_<KEY>=yes|no     e.g. TEMPLATE_SIDEKIQ=no (see the `key:` of each question)
#   TEMPLATE_DEFAULTS=yes     use the default for every question that has no ENV answer
# Without a terminal (TTY) and without an answer, the template stops instead of guessing.

def interactive?
  $stdin.tty?
end

def use_defaults?
  %w[1 y yes true].include?(ENV["TEMPLATE_DEFAULTS"].to_s.strip.downcase)
end

def stop_without_answer(var)
  say "\n  ✗ No terminal to ask the question, and #{var} is not set.", :red
  say "    Set #{var} (or TEMPLATE_DEFAULTS=yes to accept the defaults) and run again.", :red
  exit 1
end

def env_yes_no(key)
  value = ENV["TEMPLATE_#{key}"].to_s.strip.downcase
  return nil if value.empty?
  return true if %w[1 y yes true].include?(value)
  return false if %w[0 n no false].include?(value)

  say "\n  ✗ TEMPLATE_#{key} must be yes or no (got #{ENV["TEMPLATE_#{key}"].inspect}).", :red
  exit 1
end

# Choice from [label, description] pairs.
# Renders label in white + description in grey, navigable with arrow keys.
# The ENV value (if any) must be one of the labels.
def ask_choice_with_desc(question, choices_with_desc, key:)
  labels = choices_with_desc.map(&:first)
  value = ENV["TEMPLATE_#{key}"].to_s.strip
  unless value.empty?
    return value if labels.include?(value)

    say "\n  ✗ TEMPLATE_#{key}=#{value.inspect} is not one of: #{labels.join(" | ")}", :red
    exit 1
  end
  if use_defaults?
    say "  #{question} #{labels.first} (default)"
    return labels.first
  end
  stop_without_answer("TEMPLATE_#{key}") unless interactive?

  choices_map = choices_with_desc.each_with_object({}) do |(label, desc), hash|
    display = "#{label}\n     \e[90m#{desc}\e[0m"
    hash[display] = label
  end
  PROMPT.select("\n#{question}", choices_map, cycle: true, show_help: :always)
end

# Yes/No question with optional description hint shown above.
def yes_no(question, key:, description: nil, default: true)
  answer = env_yes_no(key)
  unless answer.nil?
    say "  #{question} #{answer ? "yes" : "no"} (TEMPLATE_#{key})"
    return answer
  end
  if use_defaults?
    say "  #{question} #{default ? "yes" : "no"} (default)"
    return default
  end
  stop_without_answer("TEMPLATE_#{key}") unless interactive?

  hint = description ? "\e[90m  #{description}\e[0m\n" : ""
  PROMPT.yes?("#{hint}#{question}", default: default)
end

def template_file(filename, content)
  create_file filename, content, force: true
end

# ──────────────────────────────────────────────────────────────────────────────
# Step 1: Gather configuration choices
# ──────────────────────────────────────────────────────────────────────────────
# When invoked via ./new-app, the choices that decide the `rails new` flags arrive as
# ENV vars (TEMPLATE_APP_TYPE, TEMPLATE_DB, TEMPLATE_DOCKER_BASE) and are not asked again.

say "\n" + "=" * 70
say "  Rails Application Template — Interactive Setup"
say "  Ruby #{CURRENT_RUBY_VERSION} / Rails #{CURRENT_RAILS_VERSION}"
say "=" * 70

# Development happens in Docker only (D-005). DOCKER_SETUP stays as a flag for the Docker sections below.
DOCKER_SETUP = true

# Base image of the development container (Dockerfile.dev) only; the production Dockerfile is always -slim.
DOCKER_BASE = ask_choice_with_desc(
  "Which base image for the development container (Dockerfile.dev)? The production Dockerfile always uses slim.",
  [
    ["slim",   "Debian with only what the app needs (dev image ~0.9 GB). Recommended."],
    ["full",   "Full Debian with many tools preinstalled (dev image ~1.4 GB). Handy for poking around in the container; slower to build."],
  ],
  key: "DOCKER_BASE"
)

# App type
APP_TYPE = ask_choice_with_desc(
  "What type of application are you building?",
  [
    ["API Only",                         "Rails backend only — pure JSON API, no frontend. Best for microservices or when the frontend lives in a separate repo."],
    ["Monolith (Rails-native frontend)", "Rails + Hotwire (Turbo + Stimulus) + Tailwind. Classic Rails approach — server-rendered HTML with minimal JS. Fast to build CRUD apps."],
    ["SPA (React + Vite frontend)",      "Rails API + separate React/TypeScript frontend served by Vite. Best for rich, highly interactive UIs."],
  ],
  key: "APP_TYPE"
)
IS_API   = APP_TYPE == "API Only"
IS_SPA   = APP_TYPE == "SPA (React + Vite frontend)"
IS_MONO  = APP_TYPE == "Monolith (Rails-native frontend)"

# Database
DB_CHOICE = ask_choice_with_desc(
  "Which database?",
  [
    ["PostgreSQL", "Recommended for production. Supports JSON columns, full-text search, UUID primary keys. The Rails ecosystem standard."],
    ["MySQL",      "Widely used, solid performance. Fewer advanced features than PostgreSQL but a good choice if your team already knows it."],
    ["SQLite",     "Zero configuration — single file on disk. Good for prototypes and development only. Not suitable for production with concurrent users."],
  ],
  key: "DB"
)
DB_ADAPTER = { "PostgreSQL" => "pg", "MySQL" => "mysql2", "SQLite" => "sqlite3" }[DB_CHOICE]
DB_IMAGE    = SERVICE_IMAGES[DB_CHOICE] # nil for SQLite
REDIS_IMAGE = SERVICE_IMAGES.fetch("Redis")
DB_PORT_DEFAULT = { "PostgreSQL" => 5432, "MySQL" => 3306, "SQLite" => nil }[DB_CHOICE]

# Frontend (only for SPA)
if IS_SPA
  say "\n\e[33m── ⚛️  Frontend packages (SPA mode) ────────────────────────────────\e[0m"

  USE_REACT_QUERY = yes_no(
    "⚛️  (React) Include TanStack Query?",
    key: "REACT_QUERY",
    description: "Server state management — caches API requests, auto-refetch, loading/error states. Replaces manual useEffect + fetch calls."
  )
  USE_ZUSTAND = yes_no(
    "⚛️  (React) Include Zustand?",
    key: "ZUSTAND",
    description: "Minimal client state management for UI state, auth, toasts. Simpler than Redux, more powerful than Context."
  )
  USE_HOOK_FORM = yes_no(
    "⚛️  (React) Include React Hook Form + Zod?",
    key: "HOOK_FORM",
    description: "React Hook Form handles forms with minimal re-renders. Zod validates schemas with full TypeScript type inference. Great combo for complex forms."
  )
  USE_RADIX = yes_no(
    "⚛️  (React) Include Radix UI Themes?",
    key: "RADIX",
    description: "Accessible component library — Button, Dialog, Dropdown, etc. ARIA compliant by default. Styled but fully customisable."
  )
  USE_MSW = yes_no(
    "🧪 (React) Include MSW (Mock Service Worker)?",
    key: "MSW",
    description: "Intercepts HTTP requests at the Service Worker level. Enables testing without a real backend and frontend dev without API dependency."
  )
  USE_VITEST = yes_no(
    "🧪 (React) Include Vitest + Testing Library?",
    key: "VITEST",
    description: "Vitest is a fast Vite-native test runner. Testing Library renders components and simulates real user interactions."
  )
  USE_HUSKY = yes_no(
    "🔧 (React) Include Husky (git hooks)?",
    key: "HUSKY",
    description: "Runs lint + format automatically before every commit via lint-staged. Prevents low-quality JS/TS code from entering the repo."
  )
  USE_PRETTIER = yes_no(
    "🔧 (React) Include Prettier?",
    key: "PRETTIER",
    description: "Auto-formats JS/TS/CSS/JSON. Eliminates style debates in code review. Works well alongside ESLint."
  )
end

say "\n\e[33m── 💎 Backend extras (Ruby gems) ────────────────────────────────────\e[0m"

# Backend extras
USE_RANSACK = yes_no(
  "💎 (Ruby) Include Ransack?",
  key: "RANSACK",
  description: "Generates search and sort queries from URL params. Ideal for admin panels and API filtering. Example: ?q[name_cont]=john"
)
USE_PAGINATION = yes_no(
  "💎 (Ruby) Include Kaminari?",
  key: "KAMINARI",
  description: "Most popular pagination gem for Rails. Clean API — Model.page(1).per(25). Works with ActiveRecord, JSON APIs, and views out of the box."
)
USE_AUTH = yes_no(
  "💎 (Ruby) Include Devise?",
  key: "DEVISE",
  description: "Full authentication system — registration, login, password reset, email confirmation. The most widely used auth gem in Rails."
)
USE_SERIALIZER = yes_no(
  "💎 (Ruby) Include jsonapi-serializer?",
  key: "JSONAPI_SERIALIZER",
  description: "Serialiser for JSON:API format. Controls which attributes and relationships are exposed in API responses. Faster than JBuilder for complex objects."
)
USE_SIDEKIQ = yes_no(
  "💎 (Ruby) Include Sidekiq? (replaces solid_queue)",
  key: "SIDEKIQ",
  description: "Background job processor backed by Redis. More mature than solid_queue with a rich web UI. Choose it if you already use Redis or need advanced job scheduling."
)

# ──────────────────────────────────────────────────────────────────────────────
# Configuration summary — confirm before proceeding
# ──────────────────────────────────────────────────────────────────────────────

say "\n" + "─" * 70
say "  \e[1mConfiguration Summary\e[0m"
say "─" * 70
say "  App type:     #{APP_TYPE}"
say "  Database:     #{DB_CHOICE}"
say "  Dev image:    #{DOCKER_BASE} (production Dockerfile: slim)"
if IS_SPA
  fe = []
  fe << "TanStack Query" if USE_REACT_QUERY
  fe << "Zustand" if USE_ZUSTAND
  fe << "Hook Form + Zod" if USE_HOOK_FORM
  fe << "Radix UI" if USE_RADIX
  fe << "Vitest" if USE_VITEST
  fe << "MSW" if USE_MSW
  fe << "Husky" if USE_HUSKY
  fe << "Prettier" if USE_PRETTIER
  say "  ⚛️  Frontend:  React + Vite + Tailwind v4 + ESLint"
  say "                + #{fe.join(", ")}" unless fe.empty?
end
be = []
be << "Ransack" if USE_RANSACK
be << "Kaminari" if USE_PAGINATION
be << "Devise" if USE_AUTH
be << "jsonapi-serializer" if USE_SERIALIZER
be << "Sidekiq" if USE_SIDEKIQ
say "  💎 Backend:   #{be.empty? ? "(no optional extras)" : be.join(", ")}"
say "─" * 70

unless yes_no("\nProceed with this configuration?", key: "CONFIRM")
  say "\n  Cancelled.", :red
  exit 1
end

# Warn only when running standalone (not via ./new-app)
unless ENV["TEMPLATE_APP_TYPE"]
  if IS_API
    say "\n\e[33m  TIP: For best results, use ./new-app or pass: rails new NAME --api -m rails_template.rb\e[0m"
  elsif IS_SPA
    say "\n\e[33m  TIP: For best results, use ./new-app or pass: rails new NAME --skip-hotwire --skip-javascript -m rails_template.rb\e[0m"
  end
end

say "\n✓ Setting up your application...\n"

# ──────────────────────────────────────────────────────────────────────────────
# Step 2: Gemfile — add to the Gemfile generated by `rails new`, never replace it
# ──────────────────────────────────────────────────────────────────────────────
# `rails new` already adds what matches the chosen flags (database adapter,
# importmap/turbo/stimulus for a monolith, solid_*, kamal, thruster, brakeman,
# bundler-audit, rubocop-rails-omakase, ...). Replacing the Gemfile dropped some of
# them (e.g. importmap-rails), which broke the Rails install steps that run later.

def gemfile_has?(name)
  File.read("Gemfile").match?(/^\s*gem ["']#{Regexp.escape(name)}["']/)
end

def add_gem(name, *args, **opts)
  gem(name, *args, **opts) unless gemfile_has?(name)
end

# Monolith: Tailwind (added by `rails new --css tailwind`; added here if the flag was not passed)
TAILWIND_ADDED_BY_TEMPLATE = IS_MONO && !gemfile_has?("tailwindcss-rails")
add_gem "tailwindcss-rails" if IS_MONO

add_gem "rack-cors" unless IS_MONO # CORS for API/SPA cross-origin requests
add_gem "strong_migrations"        # safe migrations

# Active Storage variants: the Rails 8.1 Gemfile has image_processing "~> 1.2", which has critical advisories
# (GHSA-jm85-wxjw-3vv5, GHSA-v99p-m5vm-fqqc; fixed in >= 2.0.3). 2.x no longer depends on ruby-vips, which the
# default :vips variant processor needs, so add it explicitly. require: false: image_processing loads vips when a
# variant is processed; loading it at boot needs libvips, which the bootstrap image (rails new) does not have.
gsub_file "Gemfile", /^gem "image_processing", "~> 1\.\d+"$/, 'gem "image_processing", "~> 2.0"'
add_gem "image_processing", "~> 2.0"
add_gem "ruby-vips", require: false

add_gem "ransack"            if USE_RANSACK
add_gem "kaminari"           if USE_PAGINATION
add_gem "devise"             if USE_AUTH
add_gem "jsonapi-serializer" if USE_SERIALIZER
add_gem "sidekiq"            if USE_SIDEKIQ

gem_group :development, :test do
  gem "dotenv-rails" # load .env in development/test
  gem "rspec-rails"
  gem "factory_bot_rails"
  gem "faker"
  gem "rubocop-rspec", require: false
  gem "rubocop-rspec_rails", require: false
  gem "rubocop-factory_bot", require: false
end

gem_group :test do
  gem "shoulda-matchers"
  gem "database_cleaner-active_record"
  gem "webmock"
end
# ──────────────────────────────────────────────────────────────────────────────
# Step 3: RuboCop configuration
# ──────────────────────────────────────────────────────────────────────────────

# Keep the Rails default style (rubocop-rails-omakase, matches the code Rails generates)
# and add the RSpec / FactoryBot cops.
template_file ".rubocop.yml", <<~YAML
  # Omakase Ruby styling for Rails (the Rails default), plus RSpec and FactoryBot cops
  inherit_gem:
    rubocop-rails-omakase: rubocop.yml

  plugins:
    - rubocop-rspec
    - rubocop-rspec_rails
    - rubocop-factory_bot

  AllCops:
    TargetRubyVersion: #{CURRENT_RUBY_VERSION.to_f}
    NewCops: enable
    Exclude:
      - "db/*schema.rb"
      - "bin/**/*"
      - "vendor/**/*"
      - "node_modules/**/*"
      - "tmp/**/*"

  # Omakase disables cops by default; turn on the RSpec / FactoryBot departments
  RSpec:
    Enabled: true
  RSpecRails:
    Enabled: true
  # The rspec-rails generators write `type: :model` etc.; keep `rails generate` output lint-clean
  RSpecRails/InferredSpecType:
    Enabled: false
  # Generated view specs check two things per example
  RSpec/MultipleExpectations:
    Max: 3
  FactoryBot:
    Enabled: true
YAML

# ──────────────────────────────────────────────────────────────────────────────
# Step 4: RSpec setup
# ──────────────────────────────────────────────────────────────────────────────

# Remove MiniTest default
remove_file "test" if File.exist?("test")

template_file ".rspec", <<~TEXT
  --require spec_helper
  --format documentation
  --color
TEXT

template_file "spec/spec_helper.rb", <<~RUBY
  # frozen_string_literal: true

  RSpec.configure do |config|
    config.expect_with :rspec do |expectations|
      expectations.include_chain_clauses_in_custom_matcher_descriptions = true
    end

    config.mock_with :rspec do |mocks|
      mocks.verify_partial_doubles = true
    end

    config.shared_context_metadata_behavior = :apply_to_host_groups
    config.filter_run_when_matching :focus
    config.example_status_persistence_file_path = "spec/examples.txt"
    config.disable_monkey_patching!
    config.warnings = true
    config.order = :random
    Kernel.srand config.seed
  end
RUBY

template_file "spec/rails_helper.rb", <<~RUBY
  # frozen_string_literal: true

  require "spec_helper"
  ENV["RAILS_ENV"] = "test"
  require_relative "../config/environment"
  abort("The Rails environment is running in production mode!") if Rails.env.production?
  require "rspec/rails"

  Dir[Rails.root.join("spec/support/**/*.rb")].sort.each { |f| require f }

  begin
    ActiveRecord::Migration.maintain_test_schema!
  rescue ActiveRecord::PendingMigrationError => e
    abort e.to_s.strip
  end

  RSpec.configure do |config|
    config.fixture_paths = [ Rails.root.join("spec/fixtures") ]
    config.use_transactional_fixtures = false
    config.infer_spec_type_from_file_location!
    config.filter_rails_from_backtrace!
    # FactoryBot::Syntax::Methods is included via spec/support/factory_bot.rb
  end
RUBY

template_file "spec/support/database_cleaner.rb", <<~RUBY
  # frozen_string_literal: true

  require "database_cleaner/active_record"

  RSpec.configure do |config|
    config.before(:suite) do
      DatabaseCleaner.strategy = :transaction
      DatabaseCleaner.clean_with(:truncation)
    end

    config.around do |example|
      DatabaseCleaner.cleaning { example.run }
    end
  end
RUBY

template_file "spec/support/shoulda_matchers.rb", <<~RUBY
  # frozen_string_literal: true

  require "shoulda/matchers"

  Shoulda::Matchers.configure do |config|
    config.integrate do |with|
      with.test_framework :rspec
      with.library :rails
    end
  end
RUBY

template_file "spec/support/factory_bot.rb", <<~RUBY
  # frozen_string_literal: true

  RSpec.configure do |config|
    config.include FactoryBot::Syntax::Methods
  end
RUBY

template_file "spec/support/webmock.rb", <<~RUBY
  # frozen_string_literal: true

  require "webmock/rspec"

  WebMock.disable_net_connect!(allow_localhost: true)
RUBY

create_file "spec/factories/.keep"
create_file "spec/models/.keep"
create_file "spec/requests/.keep"

# ──────────────────────────────────────────────────────────────────────────────
# Step 5: Initializers
# ──────────────────────────────────────────────────────────────────────────────

# The port goes into .env, docker-compose.yml and vite.config.ts: it must be a number (an answer like "y" after the
# yes/no questions broke `make up-d`). Busy ports are moved later by bin/docker-env, so the default is fine.
valid_port = ->(value) { value.to_s.strip.match?(/\A\d+\z/) && value.to_i.between?(1024, 65_535) }
vite_port = if IS_SPA
  port = ENV["TEMPLATE_VITE_PORT"].to_s.strip
  if !port.empty?
    unless valid_port.call(port)
      say "\n  ✗ TEMPLATE_VITE_PORT must be a port number between 1024 and 65535 (got #{port.inspect}).", :red
      exit 1
    end
  elsif interactive? && !use_defaults?
    port = PROMPT.ask("\nVite dev server port (a number; press Enter for 3036):", default: "3036") do |q|
      q.validate(valid_port, "Enter a port number between 1024 and 65535 (or press Enter for 3036)")
    end.to_s.strip
  else
    port = "3036"
  end
  port
else
  "3036"
end

# SPA: the Vite dev server proxies /api and /health to http://web:3000 and the request reaches
# Rails with "Host: web:3000". Allow that host in development (Host Authorization).
environment 'config.hosts << "web"', env: "development" if IS_SPA

# `bin/rails generate` output (rspec-rails templates) doesn't follow the RuboCop config: let Rails run RuboCop's
# autocorrect on generated files (the setting ships commented out in development.rb)
uncomment_lines "config/environments/development.rb", /config\.generators\.apply_rubocop_autocorrect_after_generate!/

# CORS is needed for API and SPA modes (cross-origin requests from separate frontend)
# Monolith serves from same origin — not needed
unless IS_MONO
  template_file "config/initializers/cors.rb", <<~RUBY
    # frozen_string_literal: true

    Rails.application.config.middleware.insert_before 0, Rack::Cors do
      allow do
        if Rails.env.test?
          origins "*"
          resource "*",
            headers: :any,
            methods: %i[get post put patch delete options head],
            credentials: false
        elsif Rails.env.development?
          # Any local port: host ports come from .env and can change (bin/docker-env)
          origins %r{\\Ahttp://(localhost|127\\.0\\.0\\.1)(:\\d+)?\\z}
          resource "*",
            headers: :any,
            methods: %i[get post put patch delete options head],
            credentials: true
        else
          origins ENV.fetch("ALLOWED_ORIGINS", "").split(",").map(&:strip)
          resource "*",
            headers: :any,
            methods: %i[get post put patch delete options head],
            credentials: true
        end
      end
    end
  RUBY
end

template_file "config/initializers/kaminari.rb", <<~RUBY if USE_PAGINATION
  # frozen_string_literal: true

  Kaminari.configure do |config|
    config.default_per_page = 25
    config.max_per_page = 100
    config.window = 2
  end
RUBY

if USE_SIDEKIQ
  template_file "config/initializers/sidekiq.rb", <<~RUBY
    # frozen_string_literal: true

    Sidekiq.configure_server do |config|
      config.redis = { url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0") }
    end

    Sidekiq.configure_client do |config|
      config.redis = { url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0") }
    end
  RUBY

  # Set Sidekiq as the Active Job backend (replaces solid_queue at runtime)
  environment "config.active_job.queue_adapter = :sidekiq"
end

template_file "config/initializers/filter_parameter_logging.rb", <<~RUBY
  # frozen_string_literal: true

  Rails.application.config.filter_parameters += %i[
    passw secret token _key crypt salt certificate otp ssn
    credit_card cvv bank_account
  ]
RUBY

# ──────────────────────────────────────────────────────────────────────────────
# Step 6: Environment configuration
# ──────────────────────────────────────────────────────────────────────────────

# Kaminari works automatically via Model.page(n).per(25) — no controller include needed.

# ──────────────────────────────────────────────────────────────────────────────
# Step 6b: database.yml — reads ENV vars so Docker compose "just works"
# ──────────────────────────────────────────────────────────────────────────────

# Detect Node.js version early — needed by Dockerfile.dev, CI, and version files.
detected_node = `node -v 2>/dev/null`.strip.sub(/^v/, "")
node_version  = detected_node.empty? ? "20.0.0" : detected_node
node_major    = node_version.split(".").first  # e.g. "22" — used in Dockerfile and CI

app_name = File.basename(Dir.pwd)

if DB_CHOICE == "PostgreSQL"
  template_file "config/database.yml", <<~YML
    default: &default
      adapter: postgresql
      encoding: unicode
      host: <%= ENV.fetch("DATABASE_HOST", "localhost") %>
      username: <%= ENV.fetch("DATABASE_USER", "postgres") %>
      password: <%= ENV.fetch("DATABASE_PASSWORD", "") %>
      pool: <%= ENV.fetch("RAILS_MAX_THREADS", 5) %>

    development:
      <<: *default
      database: #{app_name}_development

    test:
      <<: *default
      database: #{app_name}_test

    production:
      primary: &primary_production
        <<: *default
        database: #{app_name}_production
        username: <%= ENV.fetch("DATABASE_USER", "#{app_name}") %>
        password: <%= ENV["DATABASE_PASSWORD"] %>
      cache:
        <<: *primary_production
        database: #{app_name}_production_cache
        migrations_paths: db/cache_migrate
      queue:
        <<: *primary_production
        database: #{app_name}_production_queue
        migrations_paths: db/queue_migrate
      cable:
        <<: *primary_production
        database: #{app_name}_production_cable
        migrations_paths: db/cable_migrate
  YML
elsif DB_CHOICE == "MySQL"
  template_file "config/database.yml", <<~YML
    default: &default
      adapter: mysql2
      encoding: utf8mb4
      host: <%= ENV.fetch("DATABASE_HOST", "localhost") %>
      username: <%= ENV.fetch("DATABASE_USER", "root") %>
      password: <%= ENV.fetch("DATABASE_PASSWORD", "") %>
      pool: <%= ENV.fetch("RAILS_MAX_THREADS", 5) %>

    development:
      <<: *default
      database: #{app_name}_development

    test:
      <<: *default
      database: #{app_name}_test

    production:
      primary: &primary_production
        <<: *default
        database: #{app_name}_production
        username: <%= ENV.fetch("DATABASE_USER", "#{app_name}") %>
        password: <%= ENV["DATABASE_PASSWORD"] %>
      cache:
        <<: *primary_production
        database: #{app_name}_production_cache
        migrations_paths: db/cache_migrate
      queue:
        <<: *primary_production
        database: #{app_name}_production_queue
        migrations_paths: db/queue_migrate
      cable:
        <<: *primary_production
        database: #{app_name}_production_cable
        migrations_paths: db/cable_migrate
  YML
end
# SQLite uses the Rails default database.yml — no changes needed.

# ──────────────────────────────────────────────────────────────────────────────
# Step 7: Docker files
# ──────────────────────────────────────────────────────────────────────────────

if DOCKER_SETUP

# ---- Dockerfile (Production) ----
template_file "Dockerfile", <<~DOCKERFILE
  # syntax=docker/dockerfile:1
  # check=error=true

  # Production Dockerfile — multi-stage build with jemalloc
  # Usage:
  #   docker build -t #{app_name} .
  #   docker run -d -p 80:80 -e RAILS_MASTER_KEY=<key> --name #{app_name} #{app_name}

  ARG RUBY_VERSION=#{CURRENT_RUBY_VERSION}
  FROM docker.io/library/ruby:$RUBY_VERSION-slim AS base

  WORKDIR /rails

  RUN apt-get update -qq && \\
      apt-get install --no-install-recommends -y \\
        curl libjemalloc2 libvips #{DB_CHOICE == "PostgreSQL" ? "postgresql-client" : DB_CHOICE == "MySQL" ? "default-mysql-client" : ""} && \\
      ln -s /usr/lib/$(uname -m)-linux-gnu/libjemalloc.so.2 /usr/local/lib/libjemalloc.so && \\
      rm -rf /var/lib/apt/lists /var/cache/apt/archives

  ENV RAILS_ENV="production" \\
      BUNDLE_DEPLOYMENT="1" \\
      BUNDLE_PATH="/usr/local/bundle" \\
      BUNDLE_WITHOUT="development" \\
      LD_PRELOAD="/usr/local/lib/libjemalloc.so"

  # ---- Build stage ----
  FROM base AS build

  RUN apt-get update -qq && \\
      apt-get install --no-install-recommends -y \\
        build-essential git #{DB_CHOICE == "PostgreSQL" ? "libpq-dev" : DB_CHOICE == "MySQL" ? "libmariadb-dev" : ""} libssl-dev libyaml-dev pkg-config && \\
      rm -rf /var/lib/apt/lists /var/cache/apt/archives

  COPY Gemfile Gemfile.lock ./
  RUN bundle install && \\
      rm -rf ~/.bundle/ "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git && \\
      bundle exec bootsnap precompile -j 1 --gemfile

  COPY . .
  RUN bundle exec bootsnap precompile -j 1 app/ lib/
  RUN SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile

  # ---- Final stage ----
  FROM base

  RUN groupadd --system --gid 1000 rails && \\
      useradd rails --uid 1000 --gid 1000 --create-home --shell /bin/bash
  USER 1000:1000

  COPY --chown=rails:rails --from=build "${BUNDLE_PATH}" "${BUNDLE_PATH}"
  COPY --chown=rails:rails --from=build /rails /rails

  ENTRYPOINT ["/rails/bin/docker-entrypoint"]
  EXPOSE 80
  CMD ["./bin/thrust", "./bin/rails", "server"]
DOCKERFILE

# ---- Dockerfile.dev ----
# Debian only: slim (default) or full (alpine was dropped, decision D-015)
docker_base_tag = DOCKER_BASE == "full" ? CURRENT_RUBY_VERSION : "#{CURRENT_RUBY_VERSION}-slim"

db_pkgs = { "PostgreSQL" => "libpq-dev postgresql-client", "MySQL" => "libmariadb-dev default-mysql-client", "SQLite" => "sqlite3" }[DB_CHOICE]
dev_sys_packages = <<~SH.strip
  RUN apt-get update -qq && \\
      apt-get install --no-install-recommends -y \\
        build-essential curl git libvips libssl-dev libyaml-dev #{db_pkgs} && \\
      rm -rf /var/lib/apt/lists /var/cache/apt/archives
SH

# Node.js in the dev image: exactly the version of the bootstrap image that ran the first `npm install`
# (copied from the official node image, like bootstrap/Dockerfile). A different npm (NodeSource gave a newer one)
# rewrote package-lock.json on the first `npm install` in the vite container.
dev_node_stage = if IS_SPA
  "# Node.js #{node_version}: the same version (and npm) as the image that generated package-lock.json\n" \
    "FROM node:#{node_version}-slim AS node\n"
else
  ""
end

dev_node_install = if IS_SPA
  <<~SH.strip
    COPY --from=node /usr/local/bin/node /usr/local/bin/node
    COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
    RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm && \\
        ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx
  SH
end

template_file "Dockerfile.dev", <<~DOCKERFILE
  #{dev_node_stage}
  FROM ruby:#{docker_base_tag}

  #{dev_sys_packages}

  #{dev_node_install}

  WORKDIR /app

  # No `gem install bundler`: the Ruby image's default Bundler is the one that generated Gemfile.lock (same Ruby as
  # the bootstrap image). An installed Bundler gem has a .gem file, so Bundler added its checksum to Gemfile.lock on
  # the first `bundle check` and git showed it as modified (B39).

  ENV RAILS_ENV=development \\
      BUNDLE_PATH=/usr/local/bundle

  COPY Gemfile Gemfile.lock ./
  RUN bundle install

  #{IS_SPA ? "COPY package*.json ./\nRUN npm install\n" : ""}

  COPY . .

  EXPOSE 3000#{IS_SPA ? " #{vite_port}" : ""}

  CMD ["bundle", "exec", "rails", "server", "-b", "0.0.0.0"]
DOCKERFILE

# ---- docker-compose.yml ----
# Build as plain string lines to guarantee correct YAML indentation.

# Ports and credentials come from .env (created by bin/docker-env, see `make up`).
# Host ports are bound to 127.0.0.1 only, so the database is not reachable from the network.
env_required = "missing - run make up-d to create .env"
db_env = case DB_CHOICE
         when "PostgreSQL"
           ["DATABASE_HOST: db", "DATABASE_USER: ${DATABASE_USER:-postgres}", "DATABASE_PASSWORD: ${DATABASE_PASSWORD:?#{env_required}}"]
         when "MySQL"
           ["DATABASE_HOST: db", "DATABASE_USER: root", "DATABASE_PASSWORD: ${DATABASE_PASSWORD:?#{env_required}}"]
         else
           []
         end

compose = []
compose << "services:"

# -- DB service --
unless DB_CHOICE == "SQLite"
  compose << "  db:"
  compose << "    image: #{DB_IMAGE}"
  compose << "    environment:"
  if DB_CHOICE == "PostgreSQL"
    compose << "      POSTGRES_USER: ${DATABASE_USER:-postgres}"
    compose << "      POSTGRES_PASSWORD: ${DATABASE_PASSWORD:?#{env_required}}"
    compose << "      POSTGRES_DB: #{app_name}_development"
  elsif DB_CHOICE == "MySQL"
    compose << "      MYSQL_ROOT_PASSWORD: ${DATABASE_PASSWORD:?#{env_required}}"
    compose << "      MYSQL_DATABASE: #{app_name}_development"
    # The app connects as root; MYSQL_USER cannot be "root" (the image refuses to start)
  end
  compose << "    volumes:"
  # PostgreSQL 18+ images keep data in /var/lib/postgresql/<major>/docker, so mount the parent directory
  compose << "      - #{DB_CHOICE.downcase}_data:/var/lib/#{DB_CHOICE == "PostgreSQL" ? "postgresql" : "mysql"}"
  compose << "    ports:"
  compose << "      - \"127.0.0.1:${DB_PORT:-#{DB_PORT_DEFAULT}}:#{DB_PORT_DEFAULT}\""
  # Check over TCP (127.0.0.1), not the unix socket: during the first start the image runs a
  # temporary init server on the socket only, and a socket check would report "healthy" too early.
  compose << "    healthcheck:"
  if DB_CHOICE == "PostgreSQL"
    compose << '      test: ["CMD-SHELL", "pg_isready -h 127.0.0.1 -U $$POSTGRES_USER"]'
  elsif DB_CHOICE == "MySQL"
    compose << '      test: ["CMD-SHELL", "mysqladmin ping -h 127.0.0.1 -uroot -p\"$$MYSQL_ROOT_PASSWORD\""]'
  end
  compose << "      interval: 5s"
  compose << "      timeout: 5s"
  compose << "      retries: 30"
  compose << ""
end

# -- Web service --
web_cmd = if IS_MONO
  'bash -c "bundle check || bundle install && bundle exec rails db:prepare && bundle exec rails tailwindcss:build && rm -f tmp/pids/server.pid && bundle exec rails server -b 0.0.0.0 -p 3000"'
else
  'bash -c "bundle check || bundle install && bundle exec rails db:prepare && rm -f tmp/pids/server.pid && bundle exec rails server -b 0.0.0.0 -p 3000"'
end

compose << "  web:"
compose << "    build:"
compose << "      context: ."
compose << "      dockerfile: Dockerfile.dev"
compose << "    command: #{web_cmd}"
compose << "    volumes:"
compose << "      - .:/app"
compose << "      - gem_cache:/usr/local/bundle"
compose << "      - node_modules:/app/node_modules" if IS_SPA
compose << "    ports:"
compose << '      - "127.0.0.1:${APP_PORT:-3000}:3000"'
# Ready when Rails answers /up (so `docker compose up --wait` / `make up-d` waits for it).
# start_period covers the first `bundle install` and db:prepare.
compose << "    healthcheck:"
compose << '      test: ["CMD", "curl", "-fs", "http://localhost:3000/up"]'
compose << "      interval: 5s"
compose << "      timeout: 5s"
compose << "      retries: 10"
compose << "      start_period: 300s"
unless DB_CHOICE == "SQLite"
  compose << "    depends_on:"
  compose << "      db:"
  compose << "        condition: service_healthy"
end
compose << "    environment:"
db_env.each { |line| compose << "      #{line}" }
compose << "      REDIS_URL: redis://redis:6379/0" if USE_SIDEKIQ
compose << "      RAILS_ENV: development"
compose << "    stdin_open: true"
compose << "    tty: true"
compose << ""

# -- Tailwind service (monolith) --
if IS_MONO
  compose << "  tailwind:"
  compose << "    restart: unless-stopped"
  compose << "    build:"
  compose << "      context: ."
  compose << "      dockerfile: Dockerfile.dev"
  compose << '    command: bash -c "bundle check || bundle install && bundle exec rails tailwindcss:watch"'
  compose << "    volumes:"
  compose << "      - .:/app"
  compose << "      - gem_cache:/usr/local/bundle"
  compose << "    depends_on:"
  compose << "      - web"
  compose << "    environment:"
  compose << "      RAILS_ENV: development"
  compose << "    stdin_open: true"
  compose << "    tty: true"
  compose << ""
end

# -- Vite service (SPA) --
if IS_SPA
  compose << "  vite:"
  compose << "    restart: unless-stopped"
  compose << "    build:"
  compose << "      context: ."
  compose << "      dockerfile: Dockerfile.dev"
  # Same port inside and outside the container, so Vite's HMR websocket URL matches the browser's
  compose << "    command: bash -c \"npm install && npx vite --host 0.0.0.0 --port $${VITE_PORT}\""
  compose << "    volumes:"
  compose << "      - .:/app"
  compose << "      - node_modules:/app/node_modules"
  compose << "    ports:"
  compose << "      - \"127.0.0.1:${VITE_PORT:-#{vite_port}}:${VITE_PORT:-#{vite_port}}\""
  compose << "    environment:"
  compose << "      NODE_ENV: development"
  compose << "      VITE_PORT: ${VITE_PORT:-#{vite_port}}"
  compose << "    stdin_open: true"
  compose << "    tty: true"
  compose << ""
end

# -- Sidekiq + Redis --
if USE_SIDEKIQ
  compose << "  sidekiq:"
  compose << "    restart: unless-stopped"
  compose << "    build:"
  compose << "      context: ."
  compose << "      dockerfile: Dockerfile.dev"
  compose << '    command: bash -c "bundle check || bundle install && bundle exec sidekiq"'
  compose << "    volumes:"
  compose << "      - .:/app"
  compose << "      - gem_cache:/usr/local/bundle"
  compose << "    depends_on:"
  compose << "      web:"
  compose << "        condition: service_started"
  compose << "      redis:"
  compose << "        condition: service_healthy"
  compose << "    environment:"
  db_env.each { |line| compose << "      #{line}" }
  compose << "      REDIS_URL: redis://redis:6379/0"
  compose << "      RAILS_ENV: development"
  compose << "    stdin_open: true"
  compose << "    tty: true"
  compose << ""
  compose << "  redis:"
  compose << "    image: #{REDIS_IMAGE}"
  compose << "    ports:"
  compose << '      - "127.0.0.1:${REDIS_PORT:-6379}:6379"'
  compose << "    volumes:"
  compose << "      - redis_data:/data"
  compose << "    healthcheck:"
  compose << '      test: ["CMD", "redis-cli", "ping"]'
  compose << "      interval: 5s"
  compose << "      timeout: 5s"
  compose << "      retries: 10"
  compose << ""
end

# -- Test service --
compose << "  test:"
compose << "    build:"
compose << "      context: ."
compose << "      dockerfile: Dockerfile.dev"
compose << '    command: bash -c "bin/rails db:prepare && bundle exec rspec"'
compose << "    volumes:"
compose << "      - .:/app"
compose << "      - gem_cache:/usr/local/bundle"
compose << "      - node_modules:/app/node_modules" if IS_SPA
unless DB_CHOICE == "SQLite"
  compose << "    depends_on:"
  compose << "      db:"
  compose << "        condition: service_healthy"
end
compose << "    environment:"
db_env.each { |line| compose << "      #{line}" }
compose << "      RAILS_ENV: test"
compose << "    profiles:"
compose << "      - test"
compose << ""

# -- Volumes --
compose << "volumes:"
compose << "  gem_cache:"
compose << "  node_modules:" if IS_SPA
compose << "  #{DB_CHOICE.downcase}_data:" unless DB_CHOICE == "SQLite"
compose << "  redis_data:" if USE_SIDEKIQ

template_file "docker-compose.yml", compose.join("\n") + "\n"

# ── .dockerignore ──────────────────────────────────────────────────────────────
template_file ".dockerignore", <<~TEXT
  .git
  .gitignore
  .env
  .env.*
  !.env.example
  log/*
  tmp/*
  !tmp/pids
  node_modules
  .vite
  public/vite
  spec/
  .rspec
  .rubocop.yml
  README.md
  docs/
TEXT

end # DOCKER_SETUP

# ──────────────────────────────────────────────────────────────────────────────
# Step 7b: Makefile (Docker only or Both)
# ──────────────────────────────────────────────────────────────────────────────

if DOCKER_SETUP
  # MySQL: use the official client in the db container (the Debian client in the web image is
  # MariaDB's, which rejects MySQL 9's self-signed TLS certificate)
  make_db_console = if DB_CHOICE == "MySQL"
    "docker compose exec db sh -c 'mysql -uroot -p\"$$MYSQL_ROOT_PASSWORD\" #{app_name}_development'"
  else
    "docker compose exec web bin/rails dbconsole --include-password"
  end

  urls = ['App:      http://localhost:$$(sed -n "s/^APP_PORT=//p" .env)']
  urls << 'Frontend: http://localhost:$$(sed -n "s/^VITE_PORT=//p" .env)' if IS_SPA
  urls << "Database: 127.0.0.1:$$(sed -n \"s/^DB_PORT=//p\" .env)" if DB_PORT_DEFAULT
  urls_recipe = urls.map { |u| "\t@echo \"#{u}\"" }.join("\n")

  # SPA targets; frontend-test only with Vitest (without it package.json has no "test" script)
  frontend_targets = []
  if IS_SPA
    frontend_targets << ["frontend-install", "Install npm packages", "npm install"]
    frontend_targets << ["frontend-lint", "Run ESLint", "npm run lint"]
    frontend_targets << ["frontend-test", "Run Vitest once", "npm test -- --run"] if USE_VITEST
    frontend_targets << ["frontend-build", "TypeScript check + Vite production build", "npm run build"]
  end
  frontend_phony = frontend_targets.map { |name, _, _| " #{name}" }.join
  frontend_recipes = frontend_targets.map { |name, desc, cmd| "\n#{name}: env ## #{desc}\n\tdocker compose run --rm vite #{cmd}\n" }.join

  template_file "Makefile", <<~MAKEFILE
    # Every target that uses Docker first runs bin/docker-env: it creates .env (random passwords)
    # if missing and moves a host port that is already in use to the next free one.
    .DEFAULT_GOAL := help
    .PHONY: help env urls up up-d down down-v build logs shell console db-console setup migrate rollback seed test test-smoke lint lint-fix audit routes kamal rails bundle#{IS_SPA ? " npm" : ""}#{frontend_phony}

    # Arguments for make rails / bundle#{IS_SPA ? " / npm" : ""}, e.g. make rails ARGS="generate model Post title:string"
    ARGS ?=

    help: ## Show this help
    \t@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\\033[36m%-20s\\033[0m %s\\n", $$1, $$2}'

    env: ## Create .env if missing and pick free host ports
    \t@bin/docker-env

    urls: env ## Print the local URLs
    #{urls_recipe}

    up: env ## Start all services (foreground)
    \t@$(MAKE) --no-print-directory urls
    \tdocker compose up

    up-d: env ## Start all services in background and wait until they are ready
    \tdocker compose up -d --wait
    \t@$(MAKE) --no-print-directory urls

    # down/down-v also work without .env (docker-compose.yml requires DATABASE_PASSWORD; stopping doesn't need it)
    down: ## Stop all services
    \tDATABASE_PASSWORD=$${DATABASE_PASSWORD:-unused} docker compose down

    down-v: ## Stop and remove volumes (full reset, deletes the database)
    \tDATABASE_PASSWORD=$${DATABASE_PASSWORD:-unused} docker compose down -v

    build: env ## Rebuild Docker images
    \tdocker compose build

    logs: ## Tail logs for all services
    \tdocker compose logs -f

    shell: env ## Open bash shell in web container
    \tdocker compose exec web bash

    console: env ## Open Rails console
    \tdocker compose exec web bin/rails console

    db-console: env ## Open database console
    \t#{make_db_console}

    setup: env ## Create, migrate and seed the database (safe to re-run)
    \tdocker compose run --rm web bin/rails db:prepare

    migrate: env ## Run pending migrations
    \tdocker compose run --rm web bin/rails db:migrate

    rollback: env ## Rollback last migration
    \tdocker compose run --rm web bin/rails db:rollback

    seed: env ## Run db/seeds.rb
    \tdocker compose run --rm web bin/rails db:seed

    test: env ## Run RSpec test suite
    \tdocker compose --profile test run --rm test

    test-smoke: env ## Run smoke tests only
    \tdocker compose run --rm -e RAILS_ENV=test web bash -c "bin/rails db:prepare && bundle exec rspec spec/smoke/ --format documentation"

    lint: env ## Run RuboCop
    \tdocker compose run --rm web bundle exec rubocop

    lint-fix: env ## Run RuboCop with auto-fix
    \tdocker compose run --rm web bundle exec rubocop -a

    audit: env ## Run security audits (brakeman + bundler-audit)
    \tdocker compose run --rm web bash -c "bundle exec brakeman --no-pager && bundle exec bundler-audit check --update"

    routes: env ## Print Rails routes
    \tdocker compose run --rm web bin/rails routes

    # Kamal runs in its official image (Docker CLI + SSH inside), the version from Gemfile.lock. SSH keys come from
    # your SSH agent (ssh-add), images are built with this Docker.
    KAMAL_VERSION = $(shell sed -n 's/^    kamal (\\(.*\\))$$/\\1/p' Gemfile.lock)
    SSH_AGENT_SOCK = $(if $(filter Darwin,$(shell uname)),/run/host-services/ssh-auth.sock,$(SSH_AUTH_SOCK))

    kamal: ## Kamal deploy commands, e.g. make kamal ARGS="setup" / ARGS="deploy" / ARGS="logs"
    \tdocker run $$([ -t 0 ] && echo -it) --rm -v "$(CURDIR):/workdir" \\
    \t  -v "$(SSH_AGENT_SOCK):/run/host-services/ssh-auth.sock" -e SSH_AUTH_SOCK=/run/host-services/ssh-auth.sock \\
    \t  -v /var/run/docker.sock:/var/run/docker.sock -e KAMAL_REGISTRY_PASSWORD \\
    \t  ghcr.io/basecamp/kamal:v$(KAMAL_VERSION) $(ARGS)

    rails: env ## Any Rails command, e.g. make rails ARGS="generate model Post title:string"
    \tdocker compose run --rm web bin/rails $(ARGS)

    bundle: env ## Any Bundler command, e.g. make bundle ARGS="add pundit"
    \tdocker compose run --rm web bundle $(ARGS)
    #{IS_SPA ? "\nnpm: env ## Any npm command, e.g. make npm ARGS=\"install dayjs\"\n\tdocker compose run --rm vite npm $(ARGS)\n" : ""}#{frontend_recipes}
  MAKEFILE
end

# ──────────────────────────────────────────────────────────────────────────────
# Step 8: Frontend setup (SPA mode)
# ──────────────────────────────────────────────────────────────────────────────

if IS_SPA
  # package.json — versions come from NPM_VERSIONS at the top of this file
  npm_versions_for = ->(*names) { names.to_h { |name| [name, NPM_VERSIONS.fetch(name)] } }

  pkg_deps = npm_versions_for.call("react", "react-dom", "react-router")
  pkg_deps.merge!(npm_versions_for.call("@tanstack/react-query", "@tanstack/react-query-devtools")) if USE_REACT_QUERY
  pkg_deps.merge!(npm_versions_for.call("zustand")) if USE_ZUSTAND
  pkg_deps.merge!(npm_versions_for.call("react-hook-form", "@hookform/resolvers", "zod")) if USE_HOOK_FORM
  pkg_deps.merge!(npm_versions_for.call("@radix-ui/themes")) if USE_RADIX

  pkg_dev_deps = npm_versions_for.call(
    "@vitejs/plugin-react", "vite", "typescript", "@types/react", "@types/react-dom",
    "tailwindcss", "@tailwindcss/vite", "eslint", "@eslint/js", "typescript-eslint",
    "eslint-plugin-react-hooks", "eslint-plugin-react-refresh", "globals"
  )
  if USE_VITEST
    pkg_dev_deps.merge!(npm_versions_for.call(
      "vitest", "@vitest/ui", "@vitest/coverage-v8", "@testing-library/react", "@testing-library/dom",
      "@testing-library/jest-dom", "@testing-library/user-event", "jsdom"
    ))
  end
  pkg_dev_deps.merge!(npm_versions_for.call("msw")) if USE_MSW
  pkg_dev_deps.merge!(npm_versions_for.call("prettier", "prettier-plugin-tailwindcss")) if USE_PRETTIER
  pkg_dev_deps.merge!(npm_versions_for.call("husky", "lint-staged")) if USE_HUSKY

  pkg_scripts = {
    "dev" => "vite",
    "build" => "tsc -b && vite build",
    "preview" => "vite preview",
    "typecheck" => "tsc -b",
    "lint" => "eslint . --report-unused-disable-directives --max-warnings 0",
    "lint:fix" => "eslint . --fix"
  }
  pkg_scripts["test"] = "vitest"                          if USE_VITEST
  pkg_scripts["test:ui"] = "vitest --ui"                  if USE_VITEST
  pkg_scripts["test:coverage"] = "vitest run --coverage"  if USE_VITEST
  pkg_scripts["format"] = "prettier --write app/javascript"       if USE_PRETTIER
  pkg_scripts["format:check"] = "prettier --check app/javascript" if USE_PRETTIER
  pkg_scripts["prepare"] = "husky"                        if USE_HUSKY

  require "json"
  package_json = {
    # Without a name, npm in the container (/app) rewrites package-lock.json's "name" to "app"
    "name" => app_name,
    "private" => true,
    "type" => "module",
    "scripts" => pkg_scripts,
    "dependencies" => pkg_deps,
    "devDependencies" => pkg_dev_deps
  }
  if USE_HUSKY
    lint_staged = { "*.{ts,tsx}" => ["eslint --fix", ("prettier --write" if USE_PRETTIER)].compact }
    lint_staged["*.{json,css,md}"] = ["prettier --write"] if USE_PRETTIER
    package_json["lint-staged"] = lint_staged
  end

  template_file "package.json", JSON.pretty_generate(package_json)

  # vite.config.ts
  vite_plugins = ["react()", "tailwindcss()"]
  vite_imports = ["import react from '@vitejs/plugin-react'", "import tailwindcss from '@tailwindcss/vite'"]

  vitest_config = if USE_VITEST
    <<~VITEST.chomp
      test: {
        globals: true,
        environment: 'jsdom',
        setupFiles: ['./src/setupTests.ts'],
        include: ['src/**/*.{test,spec}.{ts,tsx}'],
        coverage: {
          provider: 'v8',
          reporter: ['text', 'lcov', 'html'],
          // Project root (git-ignored), not app/javascript (the Vitest root)
          reportsDirectory: '../../coverage',
          include: ['src/**/*.{ts,tsx}'],
          exclude: ['src/tests/**', 'src/mocks/**', 'src/setupTests.ts'],
        },
      },
    VITEST
  else
    ""
  end

  template_file "vite.config.ts", <<~TS
    #{USE_VITEST ? '/// <reference types="vitest/config" />' : ""}
    import { defineConfig } from 'vite'
    #{vite_imports.join("\n")}

    export default defineConfig({
      plugins: [
        #{vite_plugins.join(",\n    ")},
      ],
      server: {
        host: '0.0.0.0',
        port: #{vite_port},
        strictPort: true,
        proxy: {
          // Rails allows the "web" host in development (config/environments/development.rb)
          '/api': 'http://web:3000',
          '/health': 'http://web:3000',
        },
      },
      root: 'app/javascript',
      build: {
        outDir: '../../public/vite',
        emptyOutDir: true,
        rollupOptions: {
          output: {
            // Libraries in their own files: a small app chunk, better browser caching, and no
            // "chunks larger than 500 kB" warning (React + Radix in one file were over 500 kB)
            manualChunks(id: string) {
              if (!id.includes('node_modules')) return undefined
              // Devtools stay a separate, lazily loaded chunk (only fetched in development)
              if (id.includes('query-devtools')) return undefined
              if (id.includes('@radix-ui')) return 'vendor-radix'
              if (/node_modules\\/(react|react-dom|react-router|scheduler)\\//.test(id)) return 'vendor-react'
              return 'vendor'
            },
          },
        },
      },
      #{vitest_config}
    })
  TS

  # tsconfig.json
  template_file "tsconfig.json", <<~JSON
    {
      "files": [],
      "references": [
        { "path": "./tsconfig.app.json" },
        { "path": "./tsconfig.node.json" }
      ]
    }
  JSON

  template_file "tsconfig.app.json", <<~JSON
    {
      "compilerOptions": {
        "tsBuildInfoFile": "./node_modules/.tmp/tsconfig.app.tsbuildinfo",
        "target": "ES2022",
        "useDefineForClassFields": true,
        "lib": ["ES2022", "DOM", "DOM.Iterable"],
        "module": "ESNext",
        "skipLibCheck": true,
        "moduleResolution": "bundler",
        "allowImportingTsExtensions": true,
        "isolatedModules": true,
        "moduleDetection": "force",
        "noEmit": true,
        "jsx": "react-jsx",
        "strict": true,
        "noUnusedLocals": true,
        "noUnusedParameters": true,
        "noFallthroughCasesInSwitch": true,
        "noUncheckedIndexedAccess": true,
        "types": ["vite/client"]
      },
      "include": ["app/javascript/src"]
    }
  JSON

  template_file "tsconfig.node.json", <<~JSON
    {
      "compilerOptions": {
        "tsBuildInfoFile": "./node_modules/.tmp/tsconfig.node.tsbuildinfo",
        "target": "ES2022",
        "lib": ["ES2022"],
        "module": "ESNext",
        "skipLibCheck": true,
        "moduleResolution": "bundler",
        "allowImportingTsExtensions": true,
        "isolatedModules": true,
        "moduleDetection": "force",
        "noEmit": true,
        "strict": true,
        "types": []
      },
      "include": ["vite.config.ts"]
    }
  JSON


  # ESLint config
  template_file "eslint.config.js", <<~JS
    import js from '@eslint/js'
    import globals from 'globals'
    import reactHooks from 'eslint-plugin-react-hooks'
    import reactRefresh from 'eslint-plugin-react-refresh'
    import tseslint from 'typescript-eslint'

    export default tseslint.config(
      { ignores: ['dist', 'public', 'node_modules', 'coverage', 'tmp', 'vendor', 'app/assets/builds'] },
      {
        extends: [js.configs.recommended, ...tseslint.configs.recommended],
        files: ['**/*.{ts,tsx}'],
        languageOptions: {
          ecmaVersion: 2022,
          globals: globals.browser,
        },
        plugins: {
          'react-hooks': reactHooks,
          'react-refresh': reactRefresh,
        },
        rules: {
          ...reactHooks.configs.recommended.rules,
          'react-refresh/only-export-components': ['warn', { allowConstantExport: true }],
          '@typescript-eslint/no-unused-vars': ['error', { argsIgnorePattern: '^_' }],
          '@typescript-eslint/explicit-function-return-type': 'off',
          '@typescript-eslint/explicit-module-boundary-types': 'off',
        },
      },
    )
  JS

  if USE_PRETTIER
    template_file ".prettierrc", <<~JSON
      {
        "semi": false,
        "singleQuote": true,
        "tabWidth": 2,
        "trailingComma": "es5",
        "plugins": ["prettier-plugin-tailwindcss"]
      }
    JSON
    template_file ".prettierignore", <<~TEXT
      node_modules
      public/vite
      dist
      .vite
    TEXT
  end

  # React app scaffold
  run "mkdir -p app/javascript/src/{components,hooks,pages,stores,types,lib,styles,mocks}"

  template_file "app/javascript/src/main.tsx", <<~TSX
    import { StrictMode } from 'react'
    import { createRoot } from 'react-dom/client'
    import { BrowserRouter } from 'react-router'
    #{USE_REACT_QUERY ? "import { QueryClient, QueryClientProvider } from '@tanstack/react-query'" : ""}
    #{USE_REACT_QUERY ? "import { ReactQueryDevtools } from '@tanstack/react-query-devtools'" : ""}
    #{USE_RADIX ? "import { Theme } from '@radix-ui/themes'\nimport '@radix-ui/themes/styles.css'" : ""}
    import App from './App'
    import './styles/index.css'

    #{USE_REACT_QUERY ? "const queryClient = new QueryClient()" : ""}

    createRoot(document.getElementById('root')!).render(
      <StrictMode>
        #{USE_REACT_QUERY ? "<QueryClientProvider client={queryClient}>" : ""}
          #{USE_RADIX ? "<Theme>" : ""}
            <BrowserRouter>
              <App />
            </BrowserRouter>
          #{USE_RADIX ? "</Theme>" : ""}
          #{USE_REACT_QUERY ? "<ReactQueryDevtools initialIsOpen={false} />" : ""}
        #{USE_REACT_QUERY ? "</QueryClientProvider>" : ""}
      </StrictMode>,
    )
  TSX

  template_file "app/javascript/src/App.tsx", <<~TSX
    import { Routes, Route } from 'react-router'

    function App() {
      return (
        <Routes>
          <Route path="/" element={<div>Home</div>} />
          <Route path="*" element={<div>404 Not Found</div>} />
        </Routes>
      )
    }

    export default App
  TSX

  template_file "app/javascript/src/styles/index.css", <<~CSS
    @import "tailwindcss";
  CSS

  template_file "app/javascript/index.html", <<~HTML
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="UTF-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1.0" />
        <title>#{app_name.tr("_-", " ").split.map(&:capitalize).join(" ")}</title>
      </head>
      <body>
        <div id="root"></div>
        <script type="module" src="/src/main.tsx"></script>
      </body>
    </html>
  HTML

  if USE_VITEST
    template_file "app/javascript/src/setupTests.ts", <<~TS
      import '@testing-library/jest-dom/vitest'
    TS
  end

  if USE_MSW
    template_file "app/javascript/src/mocks/handlers.ts", <<~TS
      import type { RequestHandler } from 'msw'

      // Example (add `import { http, HttpResponse } from 'msw'`):
      //   http.get('/api/users', () => HttpResponse.json([])),
      export const handlers: RequestHandler[] = []
    TS

    template_file "app/javascript/src/mocks/server.ts", <<~TS
      import { setupServer } from 'msw/node'
      import { handlers } from './handlers'

      export const server = setupServer(...handlers)
    TS
  end

  if USE_ZUSTAND
    template_file "app/javascript/src/stores/toastStore.ts", <<~TS
      import { create } from 'zustand'
      import { devtools } from 'zustand/middleware'

      interface Toast {
        id: string
        message: string
        type: 'success' | 'error' | 'info' | 'warning'
      }

      interface ToastStore {
        toasts: Toast[]
        addToast: (toast: Omit<Toast, 'id'>) => void
        removeToast: (id: string) => void
        reset: () => void
      }

      export const useToastStore = create<ToastStore>()(
        devtools((set) => ({
          toasts: [],
          addToast: (toast) =>
            set((state) => ({
              toasts: [...state.toasts, { ...toast, id: crypto.randomUUID() }],
            })),
          removeToast: (id) =>
            set((state) => ({ toasts: state.toasts.filter((t) => t.id !== id) })),
          reset: () => set({ toasts: [] }),
        }))
      )
    TS
  end

  if USE_HOOK_FORM
    template_file "app/javascript/src/lib/schemas/example.schema.ts", <<~TS
      import { z } from 'zod'

      export const exampleSchema = z.object({
        name: z.string().min(1, 'Name is required'),
        email: z.string().email('Invalid email address'),
      })

      export type ExampleFormData = z.infer<typeof exampleSchema>
    TS
  end

  if USE_HUSKY
    template_file ".husky/pre-commit", <<~SH
      npx lint-staged
    SH
    run "chmod +x .husky/pre-commit"
  end
end

# ──────────────────────────────────────────────────────────────────────────────
# Step 9: Monolith-specific frontend
# ──────────────────────────────────────────────────────────────────────────────
# Importmap + Turbo + Stimulus + tailwindcss-rails: no Node, no package.json.
# (A package.json makes the Turbo/Stimulus installers switch to their Node/yarn mode.)
# Tailwind is installed by `rails new --css tailwind`, or in after_bundle below.

# ──────────────────────────────────────────────────────────────────────────────
# Step 10: .env files
# ──────────────────────────────────────────────────────────────────────────────

# .env.example is committed: placeholders only. `bin/docker-env` (run by `make up`) copies it to .env
# with random values for every "generate-me" and moves busy host ports to the next free one.
env_lines = ["# Copied to .env by bin/docker-env (make up), which fills in \"generate-me\" values and",
             "# moves a host port that is already in use to the next free one. .env is not in git.",
             "",
             "# Host ports (bound to 127.0.0.1)",
             "APP_PORT=3000"]
env_lines << "DB_PORT=#{DB_PORT_DEFAULT}" if DB_PORT_DEFAULT
env_lines << "REDIS_PORT=6379" if USE_SIDEKIQ
env_lines << "VITE_PORT=#{vite_port}" if IS_SPA
env_lines += ["", "# Application", "RAILS_ENV=development", "SECRET_KEY_BASE=generate-me"]
case DB_CHOICE
when "PostgreSQL"
  env_lines += ["", "# Database (inside Docker, DATABASE_HOST is set to db by docker-compose.yml)",
                "DATABASE_HOST=localhost", "DATABASE_USER=postgres", "DATABASE_PASSWORD=generate-me"]
when "MySQL"
  env_lines += ["", "# Database (inside Docker, DATABASE_HOST is set to db by docker-compose.yml)",
                "DATABASE_HOST=localhost", "DATABASE_USER=root", "DATABASE_PASSWORD=generate-me"]
end
env_lines += ["REDIS_URL=redis://localhost:6379/0"] if USE_SIDEKIQ
env_lines += ["", "# CORS (comma-separated, production)", "ALLOWED_ORIGINS=https://yourdomain.com",
              "", "# Optional", "RAILS_MASTER_KEY="]
template_file ".env.example", env_lines.join("\n") + "\n"

if DOCKER_SETUP
  template_file "bin/docker-env", <<~'SH'
    #!/bin/sh
    # Prepares .env for Docker (run by `make up` and the other make targets):
    #  1. Creates .env from .env.example if it is missing, with a random value for every "generate-me".
    #  2. Checks the host ports in .env (APP_PORT, DB_PORT, REDIS_PORT, VITE_PORT). A port that is
    #     already in use by another program or project is moved to the next free one and saved in .env.
    #     Ports held by this project's own running containers are left alone.
    # Needs only sh, awk and nc (or bash) — nothing to install.
    set -e
    cd "$(dirname "$0")/.."

    # Working docs (git-ignored): create missing ones from their initial state in docs/templates/ (in git)
    for template in docs/templates/*.md; do
      [ -f "$template" ] || continue
      doc="docs/$(basename "$template")"
      if [ ! -f "$doc" ]; then
        cp "$template" "$doc"
        echo "Created $doc from $template."
      fi
    done

    get_var() { sed -n "s/^$1=//p" .env | tail -n 1; }
    set_var() {
      awk -v k="$1" -v v="$2" 'BEGIN { FS = OFS = "=" } $1 == k { print k "=" v; next } { print }' .env > .env.tmp
      mv .env.tmp .env
    }
    random_hex() { od -An -tx1 -N"$1" /dev/urandom | tr -d ' \n'; }
    port_in_use() {
      if command -v nc >/dev/null 2>&1; then
        nc -z -w 1 127.0.0.1 "$1" >/dev/null 2>&1
      else
        bash -c ": </dev/tcp/127.0.0.1/$1" >/dev/null 2>&1
      fi
    }

    if [ ! -f .env ] && [ ! -f .env.example ]; then
      echo "Neither .env nor .env.example exists: restore .env.example from git (git checkout .env.example)." >&2
      exit 1
    fi

    if [ ! -f .env ]; then
      # The database volume keeps the password it was created with: a new .env (with a new random password)
      # would not match it. Stop and explain instead of creating one.
      project=${COMPOSE_PROJECT_NAME:-$(basename "$PWD" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9_-')}
      old_db=$(docker volume ls -q 2>/dev/null | grep -E "^${project}_(postgresql|mysql)_data\$" || true)
      if [ -n "$old_db" ]; then
        echo "There is no .env, but the database volume $old_db from before still exists." >&2
        echo "It keeps the password from the old .env, so a new .env with a new password would not work." >&2
        echo "  - Restore the old .env (e.g. from a backup), or" >&2
        echo "  - run 'make down-v' to delete the old database, then 'make up-d' again." >&2
        exit 1
      fi
      cp .env.example .env
      for key in $(sed -n 's/^\([A-Z_]*\)=generate-me$/\1/p' .env); do
        if [ "$key" = SECRET_KEY_BASE ]; then set_var "$key" "$(random_hex 64)"; else set_var "$key" "$(random_hex 16)"; fi
      done
      echo "Created .env with new random passwords."
    fi

    running=$(docker compose ps --services --status running 2>/dev/null || true)
    for pair in APP_PORT:web DB_PORT:db REDIS_PORT:redis VITE_PORT:vite; do
      var=${pair%%:*}
      service=${pair#*:}
      port=$(get_var "$var")
      [ -n "$port" ] || continue
      # Our own container is using it
      if printf '%s\n' "$running" | grep -qx "$service"; then continue; fi

      wanted=$port
      tries=0
      while port_in_use "$port" || [ -n "$(grep -E "^[A-Z_]+_PORT=$port\$" .env | grep -v "^$var=")" ]; do
        port=$((port + 1))
        tries=$((tries + 1))
        if [ "$tries" -gt 100 ]; then
          echo "No free port found for $var (tried $wanted-$port). Set it in .env." >&2
          exit 1
        fi
      done
      if [ "$port" != "$wanted" ]; then
        set_var "$var" "$port"
        echo "Port $wanted ($var) is already in use: using $port (saved in .env)."
      fi
    done
  SH
  run "chmod +x bin/docker-env"
end

append_to_file ".gitignore", <<~TEXT

  # Environment
  .env
  .env.local
  .env.*.local
  # Rails' /.env* above also matches .env.example: keep it in git (make creates .env from it on a new computer)
  !/.env.example

  # Node
  node_modules/
  .vite/
  public/vite/
  /coverage/

  # Editors
  .idea/
  .vscode/
  *.swp
  *.swo

  # RSpec
  spec/examples.txt
TEXT

# ──────────────────────────────────────────────────────────────────────────────
# Step 10b: npm install (before version files, so asdf/mise don't block it)
# ──────────────────────────────────────────────────────────────────────────────

if IS_SPA
  run "npm install", abort_on_failure: true
  # Normalize package-lock.json so later installs (the vite container, another npm version) don't rewrite it:
  # the first install can leave "extraneous" entries (npm 11.20), prune removes them, and the second install
  # rewrites the flags prune leaves behind. Without this, git showed package-lock.json as modified after make up-d.
  run "npm prune", abort_on_failure: true
  run "npm install", abort_on_failure: true
end

# ──────────────────────────────────────────────────────────────────────────────
# Step 10c: Version manager files — ensure correct Ruby/Node per project
# ──────────────────────────────────────────────────────────────────────────────

# .ruby-version is already created by `rails new`, but we also generate
# files for Node and multi-tool version managers.
# node_version and node_major were detected earlier (before Step 6b).

if IS_SPA
  # .node-version — read by fnm, volta, mise, nvm (with plugin)
  template_file ".node-version", <<~TEXT
    # Node.js version for this project.
    # Automatically picked up by: fnm, volta, mise, nvm (with nvm-auto plugin).
    # Install: fnm install / nvm install / mise install
    #{node_major}
  TEXT

  # .nvmrc — read specifically by nvm (Node Version Manager)
  template_file ".nvmrc", <<~TEXT
    # Node.js version for nvm (Node Version Manager).
    # Run: nvm install && nvm use
    # See: https://github.com/nvm-sh/nvm
    #{node_major}
  TEXT
end

# .tool-versions — read by asdf and mise (exact versions required)
tool_versions_content = <<~TEXT
  # Runtime versions for this project.
  # Automatically picked up by: asdf, mise.
  # Install all: asdf install / mise install
  # See: https://asdf-vm.com / https://mise.jdx.dev
  ruby #{CURRENT_RUBY_VERSION}
TEXT
tool_versions_content += "nodejs #{node_version}\n" if IS_SPA
template_file ".tool-versions", tool_versions_content

# ──────────────────────────────────────────────────────────────────────────────
# Step 11: .gitattributes — line endings, binary detection, linguist hints
# ──────────────────────────────────────────────────────────────────────────────

template_file ".gitattributes", <<~TEXT
  # Auto-detect text files and normalize line endings to LF
  * text=auto eol=lf

  # Ruby / Rails
  *.rb text eol=lf
  *.rake text eol=lf
  *.erb text eol=lf
  *.yml text eol=lf
  *.yaml text eol=lf
  *.json text eol=lf
  Gemfile text eol=lf
  Rakefile text eol=lf

  # Frontend
  *.js text eol=lf
  *.jsx text eol=lf
  *.ts text eol=lf
  *.tsx text eol=lf
  *.css text eol=lf
  *.html text eol=lf

  # Shell
  *.sh text eol=lf
  bin/* text eol=lf

  # Windows — keep CRLF
  *.bat text eol=crlf
  *.cmd text eol=crlf

  # Binary
  *.png binary
  *.jpg binary
  *.jpeg binary
  *.gif binary
  *.ico binary
  *.svg binary
  *.webp binary
  *.woff binary
  *.woff2 binary
  *.ttf binary
  *.eot binary
  *.pdf binary
  *.zip binary
  *.gz binary

  # Lock files
  Gemfile.lock text eol=lf
  package-lock.json text eol=lf

  # GitHub language stats
  db/schema.rb linguist-generated=true
  public/assets/* linguist-generated=true
  public/vite/* linguist-generated=true
  node_modules/* linguist-vendored=true
  vendor/* linguist-vendored=true

  # Export ignore
  spec/ export-ignore
  .github/ export-ignore
  .rspec export-ignore
  .rubocop.yml export-ignore
TEXT

# ──────────────────────────────────────────────────────────────────────────────
# Step 12: GitHub Actions CI
# ──────────────────────────────────────────────────────────────────────────────

run "mkdir -p .github/workflows"

# The workflow is built as a Ruby Hash and dumped with to_yaml, so the indentation is always valid.
# (Joining heredoc chunks produced invalid YAML before: GitHub would never have run the workflow.)
require "yaml"

health_options = ->(cmd) { %(--health-cmd "#{cmd}" --health-interval 10s --health-timeout 5s --health-retries 5) }

ruby_job = { "runs-on" => "ubuntu-latest" }
case DB_CHOICE
when "PostgreSQL"
  ruby_job["services"] = {
    "postgres" => {
      "image" => DB_IMAGE,
      "env" => { "POSTGRES_USER" => "postgres", "POSTGRES_PASSWORD" => "postgres", "POSTGRES_DB" => "#{app_name}_test" },
      "ports" => ["5432:5432"],
      "options" => health_options.call("pg_isready -h 127.0.0.1 -U postgres"),
    },
  }
  ci_database_url = "postgres://postgres:postgres@localhost:5432/#{app_name}_test"
when "MySQL"
  ruby_job["services"] = {
    "mysql" => {
      "image" => DB_IMAGE,
      "env" => { "MYSQL_ROOT_PASSWORD" => "rootpassword", "MYSQL_DATABASE" => "#{app_name}_test" },
      "ports" => ["3306:3306"],
      "options" => health_options.call("mysqladmin ping -h 127.0.0.1 -prootpassword"),
    },
  }
  ci_database_url = "mysql2://root:rootpassword@localhost:3306/#{app_name}_test"
else
  ci_database_url = nil # SQLite: Rails' default storage/test.sqlite3 from config/database.yml
end

ruby_job["steps"] = [
  { "uses" => "actions/checkout@v4" },
  { "name" => "Set up Ruby", "uses" => "ruby/setup-ruby@v1",
    "with" => { "ruby-version" => CURRENT_RUBY_VERSION, "bundler-cache" => true } },
  { "name" => "Run security audit",
    "run" => "bundle exec bundler-audit check --update\nbundle exec brakeman --no-pager\n" },
  { "name" => "Run RuboCop", "run" => "bundle exec rubocop" },
  # db:prepare: a fresh app has no db/schema.rb until its first migration (db:schema:load would fail)
  { "name" => "Run RSpec", "env" => { "RAILS_ENV" => "test", "DATABASE_URL" => ci_database_url }.compact,
    "run" => "bin/rails db:prepare\nbundle exec rspec\n" },
]

ci_jobs = { "ruby-tests" => ruby_job }

if IS_SPA
  frontend_steps = [
    { "uses" => "actions/checkout@v4" },
    { "name" => "Set up Node.js", "uses" => "actions/setup-node@v4",
      "with" => { "node-version" => node_major.to_s, "cache" => "npm" } },
    { "name" => "Install dependencies", "run" => "npm install" },
    # Production dependencies only: the dev toolchain (eslint) has known moderate advisories
    { "name" => "Audit production dependencies", "run" => "npm audit --omit=dev" },
    { "name" => "Run ESLint", "run" => "npm run lint" },
    { "name" => "Build (TypeScript check + Vite production build)", "run" => "npm run build" },
  ]
  frontend_steps << { "name" => "Check formatting", "run" => "npm run format:check" } if USE_PRETTIER
  frontend_steps << { "name" => "Run Vitest", "run" => "npm run test:coverage" } if USE_VITEST
  ci_jobs["frontend-tests"] = { "runs-on" => "ubuntu-latest", "steps" => frontend_steps }
end

ci_workflow = {
  "name" => "CI",
  "on" => {
    "push" => { "branches" => %w[main develop] },
    "pull_request" => { "branches" => %w[main develop] },
    # Daily run: catches new security advisories (bundler-audit, npm audit) while the code does not change
    "schedule" => [{ "cron" => "0 5 * * *" }],
    "workflow_dispatch" => nil, # "Run workflow" button on GitHub
  },
  "jobs" => ci_jobs,
}

template_file ".github/workflows/ci.yml", "# Generated by rails_template.rb\n" + ci_workflow.to_yaml

# Dependabot: weekly pull requests with dependency updates, checked by the CI above.
# Minor and patch updates are grouped into one PR per ecosystem to keep the noise down.
# (Security updates are switched on in the GitHub repo settings: Code security -> Dependabot security updates.)
dependabot_update = lambda do |ecosystem|
  {
    "package-ecosystem" => ecosystem,
    "directory" => "/",
    "schedule" => { "interval" => "weekly" },
    "groups" => { "#{ecosystem}-minor-patch" => { "update-types" => %w[minor patch] } },
  }
end
dependabot_ecosystems = %w[bundler]
dependabot_ecosystems << "npm" if IS_SPA
dependabot_ecosystems += %w[github-actions docker]
dependabot_config = { "version" => 2, "updates" => dependabot_ecosystems.map(&dependabot_update) }
template_file ".github/dependabot.yml", "# Generated by rails_template.rb\n" + dependabot_config.to_yaml

# ──────────────────────────────────────────────────────────────────────────────
# Step 13: Bundle & finalize — runs after bundle install completes.
# Generates smoke tests, health controller, DEVELOPMENT.md, initial git commit.
# ──────────────────────────────────────────────────────────────────────────────

after_bundle do
  # Monolith without `--css tailwind`: the gem was added in Step 2, install it now.
  rails_command "tailwindcss:install", abort_on_failure: true if TAILWIND_ADDED_BY_TEMPLATE

  # NOTE: npm install was already run before version manager files were
  # generated (Step 10b) to avoid asdf/mise blocking on missing Node version.

  # NOTE: We skip `generate "rspec:install"` because Step 4 already creates
  # .rspec, spec_helper.rb, and rails_helper.rb with our custom configuration.
  # Running the generator here would overwrite them with RSpec defaults.

  # Devise install
  if USE_AUTH
    generate "devise:install"
    say "\n⚠️  Remember to: rails generate devise User", :yellow
  end

  # ──────────────────────────────────────────────────────────────────────────
  # Smoke tests — RSpec
  # ──────────────────────────────────────────────────────────────────────────

  template_file "spec/smoke/rails_smoke_spec.rb", <<~RUBY
    # frozen_string_literal: true

    require "rails_helper"

    # Smoke test — proves RSpec, Rails env, and DB connection all work.
    # Run with: bundle exec rspec spec/smoke/ --format documentation

    RSpec.describe "RSpec smoke test", type: :request do
      describe "Rails environment" do
        it "is running in test mode" do
          expect(Rails.env.test?).to be true
        end

        it "has a valid Rails application" do
          expect(Rails.application).not_to be_nil
        end

        it "can reach the database" do
          expect { ActiveRecord::Base.connection.execute("SELECT 1") }.not_to raise_error
        end
      end

      describe "GET /health" do
        it "returns 200 OK" do
          get "/health"
          expect(response).to have_http_status(:ok)
        end

        it "returns JSON with status ok" do
          get "/health"
          json = JSON.parse(response.body)
          expect(json["status"]).to eq("ok")
        end
      end
    end
  RUBY

  template_file "spec/smoke/factory_bot_smoke_spec.rb", <<~RUBY
    # frozen_string_literal: true

    require "rails_helper"

    # Smoke test — proves FactoryBot and Faker are wired correctly.
    # Run with: bundle exec rspec spec/smoke/ --format documentation

    RSpec.describe FactoryBot do
      it "makes build available in specs" do
        expect(respond_to?(:build)).to be true
      end

      it "makes create available in specs" do
        expect(respond_to?(:create)).to be true
      end

      describe "with Faker" do
        it "generates names" do
          expect(Faker::Name.name).not_to be_empty
        end

        it "generates emails" do
          expect(Faker::Internet.email).to include("@")
        end
      end
    end
  RUBY

  if IS_MONO
    # Monolith frontend: importmap (Turbo + Stimulus), Tailwind CSS, and every asset the layout links to.
    template_file "spec/smoke/frontend_smoke_spec.rb", <<~'RUBY'
      # frozen_string_literal: true

      require "rails_helper"

      # Smoke test — proves the Rails-native frontend is wired: the layout has the importmap with
      # Turbo and Stimulus, links the built Tailwind CSS, and every asset it points to is served.
      # Run with: bundle exec rspec spec/smoke/ --format documentation

      RSpec.describe "Frontend smoke test", type: :request do
        # inline: (not html:) — html: triggers a Ruby 4.0 warning inside Action View
        let(:html) { ApplicationController.render(inline: "", layout: "application") }
        # Asset URLs in tags (src/href) and in the importmap JSON
        let(:asset_paths) { html.scan(%r{"(/assets/[^"]+)"}).flatten.uniq }

        it "pins Turbo and Stimulus in the importmap" do
          expect(html).to include("@hotwired/turbo-rails").and include("@hotwired/stimulus")
        end

        it "links the built Tailwind CSS" do
          expect(asset_paths).to include(a_string_matching(%r{\A/assets/tailwind-\h+\.css\z}))
        end

        it "serves every asset the layout links to" do
          statuses = asset_paths.to_h do |path|
            get path
            [ path, response.status ]
          end
          expect(statuses).to all(satisfy { |_path, status| status == 200 })
        end
      end
    RUBY

    # app/assets/builds/tailwind.css is git-ignored: build it once if missing (fresh clone, CI, test container)
    template_file "spec/support/tailwind.rb", <<~'RUBY'
      # frozen_string_literal: true

      # Builds Tailwind once if app/assets/builds/tailwind.css is missing (fresh clone, CI), so the
      # layout links it in specs.
      RSpec.configure do |config|
        config.before(:suite) do
          css = Rails.root.join("app/assets/builds/tailwind.css")
          system("bin/rails", "tailwindcss:build", exception: true) unless css.exist?
        end
      end
    RUBY
  end

  # Health endpoint — used by smoke tests, Docker healthchecks, and load balancers
  template_file "app/controllers/health_controller.rb", <<~RUBY
    # frozen_string_literal: true

    class HealthController < ApplicationController
      def show
        render json: { status: "ok", env: Rails.env }
      end
    end
  RUBY
  route 'get "/health", to: "health#show"'

  # ──────────────────────────────────────────────────────────────────────────
  # Versioned JSON API (API and SPA apps): /api/v1, the base for shop backends (Phase 5)
  # ──────────────────────────────────────────────────────────────────────────
  unless IS_MONO
    template_file "app/controllers/api/v1/base_controller.rb", <<~'RUBY'
      # frozen_string_literal: true

      module Api
        module V1
          # Base class for every /api/v1 controller: JSON only, no sessions or CSRF (also in an SPA app),
          # and one error format: { "error": { "code": "...", "message": "...", "details": { ... } } }
          class BaseController < ActionController::API
            rescue_from ActiveRecord::RecordNotFound do |error|
              render_error(:not_found, "not_found", "#{error.model || "Record"} not found")
            end

            rescue_from ActionController::ParameterMissing do |error|
              render_error(:bad_request, "parameter_missing", error.message)
            end

            rescue_from ActiveRecord::RecordInvalid do |error|
              render_error(:unprocessable_content, "validation_failed", "Validation failed",
                           error.record.errors.to_hash)
            end

            # Unknown /api/v1 paths (the catch-all route in config/routes.rb)
            def route_not_found
              render_error(:not_found, "route_not_found", "No route for #{request.method} #{request.path}")
            end

            private

            def render_error(status, code, message, details = nil)
              error = { code:, message: }
              error[:details] = details if details
              render json: { error: }, status:
            end
          end
        end
      end
    RUBY

    template_file "app/controllers/api/v1/status_controller.rb", <<~'RUBY'
      # frozen_string_literal: true

      module Api
        module V1
          # GET /api/v1/status: a minimal endpoint to check the API (and an example for new controllers)
          class StatusController < BaseController
            def show
              render json: { status: "ok", api_version: "v1", time: Time.current.iso8601 }
            end
          end
        end
      end
    RUBY

    route <<~'RUBY'
      namespace :api, defaults: { format: :json } do
        namespace :v1 do
          get "status", to: "status#show"

          # Add API routes above this line. Unknown /api/v1 paths get a JSON 404 (keep it last).
          match "*path", to: "base#route_not_found", via: :all
        end
      end
    RUBY

    template_file "spec/requests/api/v1/status_spec.rb", <<~'RUBY'
      # frozen_string_literal: true

      require "rails_helper"

      RSpec.describe "API v1 status", type: :request do
        it "returns ok as JSON" do
          get "/api/v1/status"

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body).to include("status" => "ok", "api_version" => "v1")
        end

        it "answers unknown API paths with a JSON 404" do
          get "/api/v1/no-such-thing"

          expect(response).to have_http_status(:not_found)
          expect(response.parsed_body.dig("error", "code")).to eq("route_not_found")
        end
      end
    RUBY

    template_file "spec/controllers/api/v1/base_controller_spec.rb", <<~'RUBY'
      # frozen_string_literal: true

      require "rails_helper"

      # The JSON error format of every /api/v1 controller
      RSpec.describe Api::V1::BaseController do
        let(:widget_class) do
          Class.new do
            include ActiveModel::Model
            attr_accessor :name

            validates :name, presence: true

            def self.name = "Widget"
          end
        end

        controller do
          def index = raise(ActiveRecord::RecordNotFound.new("missing", "Product"))
          def show = params.require(:product)

          def create
            widget = self.class.widget_class.new
            widget.validate
            raise ActiveRecord::RecordInvalid, widget
          end

          class << self
            attr_accessor :widget_class
          end
        end

        before { controller.class.widget_class = widget_class }

        it "renders 404 for a missing record" do
          get :index

          expect(response).to have_http_status(:not_found)
          expect(response.parsed_body["error"]).to include("code" => "not_found", "message" => "Product not found")
        end

        it "renders 400 for a missing parameter" do
          get :show, params: { id: 1 }

          expect(response).to have_http_status(:bad_request)
          expect(response.parsed_body.dig("error", "code")).to eq("parameter_missing")
        end

        it "renders 422 with the validation errors" do
          post :create

          expect(response).to have_http_status(:unprocessable_content)
          expect(response.parsed_body["error"]).to include(
            "code" => "validation_failed", "details" => { "name" => [ "can't be blank" ] }
          )
        end
      end
    RUBY
  end

  # ──────────────────────────────────────────────────────────────────────────
  # Smoke tests — Vitest (SPA mode only)
  # ──────────────────────────────────────────────────────────────────────────

  if IS_SPA && USE_VITEST
    template_file "app/javascript/src/tests/smoke/app.smoke.test.tsx", <<~TSX
      // Vitest smoke test — proves React + Testing Library + Vitest are wired.
      // Run with: npm test -- --reporter=verbose

      import { describe, it, expect } from 'vitest'
      import { render, screen } from '@testing-library/react'
      import { MemoryRouter } from 'react-router'
      import App from '../../App'

      describe('Vitest smoke test', () => {
        it('renders without crashing', () => {
          const { container } = render(
            <MemoryRouter>
              <App />
            </MemoryRouter>
          )
          expect(container).toBeTruthy()
        })

        it('renders the home route', () => {
          render(
            <MemoryRouter initialEntries={['/']}>
              <App />
            </MemoryRouter>
          )
          expect(screen.getByText(/home/i)).toBeInTheDocument()
        })

        it('renders 404 for unknown route', () => {
          render(
            <MemoryRouter initialEntries={['/this-does-not-exist']}>
              <App />
            </MemoryRouter>
          )
          expect(screen.getByText(/404/i)).toBeInTheDocument()
        })
      })
    TSX

    template_file "app/javascript/src/tests/smoke/env.smoke.test.ts", <<~TS
      // Smoke test — proves TypeScript compilation + Vitest globals work.
      import { describe, it, expect } from 'vitest'

      describe('Environment smoke test', () => {
        it('runs in test environment', () => {
          expect(import.meta.env.MODE).toBe('test')
        })

        it('has a working crypto.randomUUID', () => {
          const id = crypto.randomUUID()
          expect(id).toMatch(/^[0-9a-f-]{36}$/)
        })

        it('TypeScript strict mode does not break at runtime', () => {
          const add = (a: number, b: number): number => a + b
          expect(add(1, 2)).toBe(3)
        })
      })
    TS

    if USE_MSW
      template_file "app/javascript/src/tests/smoke/msw.smoke.test.ts", <<~TS
        // Smoke test — proves MSW server setup is correct.
        import { describe, it, expect, beforeAll, afterAll, afterEach } from 'vitest'
        import { server } from '../../mocks/server'
        import { http, HttpResponse } from 'msw'

        beforeAll(() => server.listen())
        afterEach(() => server.resetHandlers())
        afterAll(() => server.close())

        describe('MSW smoke test', () => {
          it('intercepts a mocked GET request', async () => {
            server.use(
              http.get('/api/smoke', () =>
                HttpResponse.json({ ok: true }, { status: 200 })
              )
            )

            const res = await fetch('/api/smoke')
            const data = await res.json()

            expect(res.status).toBe(200)
            expect(data.ok).toBe(true)
          })

          it('passes through unhandled requests without crashing', async () => {
            // No handler registered — MSW should not throw
            expect(() => server.resetHandlers()).not.toThrow()
          })
        })
      TS
    end

    if USE_ZUSTAND
      template_file "app/javascript/src/tests/smoke/zustand.smoke.test.ts", <<~TS
        // Smoke test — proves Zustand store initialises and mutates state.
        import { describe, it, expect, beforeEach } from 'vitest'
        import { useToastStore } from '../../stores/toastStore'
        import { act } from '@testing-library/react'

        describe('Zustand store smoke test', () => {
          beforeEach(() => {
            act(() => useToastStore.getState().reset())
          })

          it('starts with empty toasts', () => {
            expect(useToastStore.getState().toasts).toHaveLength(0)
          })

          it('adds a toast', () => {
            act(() =>
              useToastStore.getState().addToast({ message: 'Hello', type: 'success' })
            )
            expect(useToastStore.getState().toasts).toHaveLength(1)
            expect(useToastStore.getState().toasts[0]?.message).toBe('Hello')
          })

          it('removes a toast by id', () => {
            act(() =>
              useToastStore.getState().addToast({ message: 'Remove me', type: 'info' })
            )
            const id = useToastStore.getState().toasts[0]?.id ?? ''
            act(() => useToastStore.getState().removeToast(id))
            expect(useToastStore.getState().toasts).toHaveLength(0)
          })
        })
      TS
    end

  end

  # ──────────────────────────────────────────────────────────────────────────
  # DEVELOPMENT.md documentation
  # ──────────────────────────────────────────────────────────────────────────

  frontend_section = if IS_SPA
    <<~MD
      ## Frontend (React + Vite)

      The React app lives in `app/javascript/src/`. Vite serves it on port **#{vite_port}**.

      ### Start frontend only

      ```bash
      docker compose up vite
      ```

      ### Frontend URLs
      | Service      | URL                            |
      |--------------|--------------------------------|
      | React app    | http://localhost:VITE_PORT (`make urls`) |
      | Rails API    | http://localhost:APP_PORT (`make urls`)  |
      | Vite proxy   | `/api/*` → `http://web:3000`  |

      ### Frontend tests (Vitest)
      #{USE_VITEST ? <<~VITEST
      Run all tests:

      ```bash
      npm test
      ```

      Run with UI dashboard:

      ```bash
      npm run test:ui
      ```

      Run with coverage report:

      ```bash
      npm run test:coverage
      ```

      Run only smoke tests:

      ```bash
      npm test -- src/tests/smoke/
      ```

      Run a single file:

      ```bash
      npm test -- src/tests/smoke/app.smoke.test.tsx
      ```

      Watch mode (default in development):

      ```bash
      npm test -- --watch
      ```
      VITEST
      : "Vitest not configured for this project."}

      #{USE_PRETTIER ? "### Code formatting\n\nFormat all files:\n\n```bash\nnpm run format\n```\n\nCI check only:\n\n```bash\nnpm run format:check\n```\n" : ""}

      #{USE_HUSKY ? "### Git hooks (Husky)\nHusky runs `lint-staged` on every commit. To skip in emergencies:\n```bash\ngit commit --no-verify -m \"message\"\n```\n" : ""}
    MD
  elsif IS_MONO
    <<~MD
      ## Frontend (Tailwind + Turbo + Stimulus)

      Tailwind is compiled by the `tailwind` Docker service.

      Watch for changes (runs alongside web):

      ```bash
      docker compose up tailwind
      ```

      One-off build:

      ```bash
      docker compose run --rm web bin/rails tailwindcss:build
      ```
    MD
  else
    ""
  end

  db_setup_section = if DB_CHOICE == "PostgreSQL"
    <<~MD
      ## Database (PostgreSQL)

      ### Initial setup

      Start DB only:

      ```bash
      docker compose up db -d
      ```

      Create and migrate:

      ```bash
      docker compose run --rm web bin/rails db:create
      docker compose run --rm web bin/rails db:migrate
      docker compose run --rm web bin/rails db:seed
      ```

      ### Migrations

      Generate a migration:

      ```bash
      docker compose run --rm web bin/rails generate migration AddColumnToTable column:type
      ```

      Run pending migrations:

      ```bash
      docker compose run --rm web bin/rails db:migrate
      ```

      Rollback last migration:

      ```bash
      docker compose run --rm web bin/rails db:rollback
      ```

      Rollback N steps:

      ```bash
      docker compose run --rm web bin/rails db:rollback STEP=3
      ```

      Show migration status:

      ```bash
      docker compose run --rm web bin/rails db:migrate:status
      ```

      Reset (drop + create + migrate + seed):

      ```bash
      docker compose run --rm web bin/rails db:reset
      ```

      ### Direct DB access

      ```bash
      docker compose exec db psql -U postgres -d #{app_name}_development
      ```
    MD
  elsif DB_CHOICE == "MySQL"
    <<~MD
      ## Database (MySQL)

      ### Initial setup

      Start DB and create/migrate:

      ```bash
      docker compose up db -d
      docker compose run --rm web bin/rails db:create
      docker compose run --rm web bin/rails db:migrate
      ```

      ### Migrations

      Generate a migration:

      ```bash
      docker compose run --rm web bin/rails generate migration AddColumnToTable column:type
      ```

      Run pending migrations:

      ```bash
      docker compose run --rm web bin/rails db:migrate
      ```

      Rollback last migration:

      ```bash
      docker compose run --rm web bin/rails db:rollback
      ```

      Show migration status:

      ```bash
      docker compose run --rm web bin/rails db:migrate:status
      ```

      Reset (drop + create + migrate + seed):

      ```bash
      docker compose run --rm web bin/rails db:reset
      ```

      ### Direct DB access

      ```bash
      docker compose exec db sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" #{app_name}_development'
      ```
    MD
  else
    <<~MD
      ## Database (SQLite)

      ### Initial setup

      ```bash
      docker compose run --rm web bin/rails db:create db:migrate db:seed
      ```

      ### Migrations

      Generate a migration:

      ```bash
      docker compose run --rm web bin/rails generate migration AddColumnToTable column:type
      ```

      Run pending migrations:

      ```bash
      docker compose run --rm web bin/rails db:migrate
      ```

      Rollback last migration:

      ```bash
      docker compose run --rm web bin/rails db:rollback
      ```

      Show migration status:

      ```bash
      docker compose run --rm web bin/rails db:migrate:status
      ```
    MD
  end

  sidekiq_section = USE_SIDEKIQ ? <<~MD : ""
    ## Background Jobs (Sidekiq)

    Start Sidekiq worker:

    ```bash
    docker compose up sidekiq
    ```

    Access Sidekiq Web UI (add route to `config/routes.rb` first):

    ```ruby
    require 'sidekiq/web'
    mount Sidekiq::Web => '/sidekiq'
    ```

    Inspect queues via Rails console:

    ```bash
    docker compose run --rm web bin/rails console
    ```

    Then inside the console:

    ```ruby
    Sidekiq::Queue.all.map { |q| [q.name, q.size] }
    ```
  MD

  # ──────────────────────────────────────────────────────────────────────────
  # README.md — replaces the Rails placeholder ("This README would normally document ...")
  # ──────────────────────────────────────────────────────────────────────────
  app_title = app_name.tr("_-", " ").split.map(&:capitalize).join(" ")
  stack = { IS_API => "Rails API (JSON only, no frontend)",
            IS_MONO => "Rails with server-rendered pages: Hotwire (Turbo + Stimulus) and Tailwind CSS",
            IS_SPA => "Rails API + React/TypeScript frontend (Vite, Tailwind CSS) in `app/javascript/src`" }[true]
  extras = []
  extras << "Ransack (search/sort)" if USE_RANSACK
  extras << "Kaminari (pagination)" if USE_PAGINATION
  extras << "Devise (authentication)" if USE_AUTH
  extras << "jsonapi-serializer" if USE_SERIALIZER
  extras << "Sidekiq + Redis (background jobs)" if USE_SIDEKIQ
  if IS_SPA
    extras << "TanStack Query" if USE_REACT_QUERY
    extras << "Zustand" if USE_ZUSTAND
    extras << "React Hook Form + Zod" if USE_HOOK_FORM
    extras << "Radix UI Themes" if USE_RADIX
    extras << "MSW" if USE_MSW
    extras << "Vitest + Testing Library" if USE_VITEST
    extras << "Husky + lint-staged" if USE_HUSKY
    extras << "Prettier" if USE_PRETTIER
  end

  readme = []
  readme << "# #{app_title}"
  readme << ""
  readme << "#{stack}, with #{DB_CHOICE}. Ruby #{CURRENT_RUBY_VERSION}, Rails #{CURRENT_RAILS_VERSION}#{IS_SPA ? ", Node.js #{node_major}" : ""}."
  readme << "Everything runs in Docker: the only requirements are **Docker** (OrbStack, Docker Desktop or Docker Engine),"
  readme << "**git** and **make**. Nothing else is installed on your computer."
  readme << ""
  readme << "Included: #{extras.join(", ")}." unless extras.empty?
  readme << "" unless extras.empty?
  readme << "## Quick start"
  readme << ""
  readme << "```sh"
  readme << "git clone <repo-url> #{app_name}"
  readme << "cd #{app_name}"
  readme << "make up-d          # creates .env (random passwords), starts everything, waits, prints the URLs"
  readme << "make test-smoke    # quick check that everything works"
  readme << "```"
  readme << ""
  readme << "The first `make up-d` builds the Docker images and takes a few minutes. `make urls` prints the URLs again."
  readme << "Host ports come from `.env` and are bound to 127.0.0.1; if a port is in use, the next free one is picked."
  readme << ""
  readme << "## Common commands"
  readme << ""
  readme << "| Command | What it does |"
  readme << "|---|---|"
  readme << "| `make up-d` / `make down` | Start in the background / stop (data is kept) |"
  readme << "| `make urls` / `make logs` | Show the URLs / follow the logs |"
  readme << "| `make test` / `make test-smoke` | All RSpec tests / smoke tests |"
  readme << "| `make lint` / `make audit` | RuboCop / Brakeman + Bundler Audit |"
  readme << "| `make console` / `make db-console` / `make shell` | Rails console / database console / shell in the web container |"
  readme << "| `make migrate` / `make setup` | Run migrations / prepare the database (safe to re-run) |"
  readme << "| `make rails ARGS=\"...\"` / `make bundle ARGS=\"...\"` | Any Rails or Bundler command, e.g. `make rails ARGS=\"generate model Post title:string\"`, `make bundle ARGS=\"add pundit\"` |"
  readme << "| `make npm ARGS=\"...\"` | Any npm command, e.g. `make npm ARGS=\"install dayjs\"` |" if IS_SPA
  readme << "| `make kamal ARGS=\"...\"` | Deploy with Kamal, e.g. `make kamal ARGS=\"deploy\"` (see DEVELOPMENT.md) |"
  if IS_SPA
    readme << "| `make frontend-test` | Vitest (frontend tests) |" if USE_VITEST
    readme << "| `make frontend-lint` / `make frontend-build` | ESLint / TypeScript check + production build |"
  end
  readme << "| `make down-v` | Stop and delete the volumes (**deletes the database**) |"
  readme << "| `make help` | All commands |"
  readme << ""
  readme << "## Project layout"
  readme << ""
  readme << "- `app/`, `config/`, `db/`: the Rails application"
  readme << "- `app/controllers/api/v1/`: the JSON API (`BaseController` with the error format, example `GET /api/v1/status`)" unless IS_MONO
  readme << "- `app/javascript/src/`: the React app (entry `main.tsx`, routes in `App.tsx`)" if IS_SPA
  readme << "- `app/views/`, `app/javascript/controllers/`, `app/assets/tailwind/`: pages, Stimulus controllers, Tailwind" if IS_MONO
  readme << "- `spec/`: RSpec tests (`spec/smoke/` checks the setup)"
  readme << "- `docker-compose.yml`, `Dockerfile.dev`, `Makefile`, `bin/docker-env`: local development in Docker"
  readme << "- `Dockerfile`, `config/deploy.yml`: production image and Kamal deploy configuration"
  readme << "- `.github/workflows/ci.yml`, `.github/dependabot.yml`: CI and dependency updates"
  readme << ""
  readme << "## CI and dependency updates"
  readme << ""
  readme << "GitHub Actions runs the audit, RuboCop and RSpec#{IS_SPA ? ", plus npm audit, ESLint, the production build#{USE_PRETTIER ? ", Prettier" : ""}#{USE_VITEST ? " and Vitest" : ""}" : ""}"
  readme << "on every push and pull request to `main`/`develop`, daily at 05:00 UTC and on demand (Actions → CI → Run workflow)."
  readme << "Dependabot opens weekly update pull requests. For immediate security updates, switch on"
  readme << "**Settings → Code security → Dependabot security updates** in the GitHub repository."
  readme << ""
  readme << "## More"
  readme << ""
  readme << "- [DEVELOPMENT.md](DEVELOPMENT.md): the full developer guide (Docker services, database, testing, deployment)."
  readme << "- [AGENTS.md](AGENTS.md): instructions for AI coding agents (Claude Code reads it through CLAUDE.md)."
  readme << "- `docs/`: the working notes (plan, phases, decisions, session log): local, not in git; their initial state is"
  readme << "  in `docs/templates/` and `make` creates missing ones from it."
  readme << ""
  readme << "> `.env` is created by `make` and is not in git. The database keeps the password it was created with: if"
  readme << "> `.env` is gone, `make` stops and explains (restore it, or `make down-v` to delete the database)."
  readme << ""
  readme << "Generated with rails_template.rb on #{Time.now.strftime("%Y-%m-%d")}."
  template_file "README.md", readme.join("\n") + "\n"

  # ──────────────────────────────────────────────────────────────────────────
  # AGENTS.md + CLAUDE.md and the working docs (decisions D-007, D-017)
  # ──────────────────────────────────────────────────────────────────────────
  # AGENTS.md: project instructions for AI coding agents (cross-tool convention), committed. CLAUDE.md imports it.
  # docs/*.md: working notes, git-ignored; their initial state is committed in docs/templates/ and bin/docker-env
  # (run by make) recreates missing ones from it.
  today = Time.now.strftime("%Y-%m-%d")
  frontend_checks = IS_SPA ? ", `make frontend-lint`#{USE_VITEST ? ", `make frontend-test`" : ""}" : ""

  agents = []
  agents << "# AGENTS.md"
  agents << ""
  agents << "Instructions for AI coding agents working on this project (Claude Code reads them through `CLAUDE.md`)."
  agents << "Keep them about the project; personal preferences (language, git habits) belong in your own user settings."
  agents << ""
  agents << "## Project"
  agents << ""
  agents << "#{app_title}: #{stack}, with #{DB_CHOICE}. Created with rails_template.rb on #{today}"
  agents << "(Ruby #{CURRENT_RUBY_VERSION}, Rails #{CURRENT_RAILS_VERSION}#{IS_SPA ? ", Node.js #{node_version}" : ""})."
  agents << "Included: #{extras.join(", ")}." unless extras.empty?
  agents << "What the project is for, its scope and its phases: `docs/plan.md` and `docs/phases.md`."
  agents << ""
  agents << "## Rules"
  agents << ""
  agents << "- **Everything runs in Docker through `make`** (`make help` lists the commands); nothing is installed on the"
  agents << "  host. Use `make rails ARGS=\"...\"`, `make bundle ARGS=\"...\"`#{IS_SPA ? ", `make npm ARGS=\"...\"`" : ""} instead of running"
  agents << "  `bin/rails`, `bundle`#{IS_SPA ? ", `npm`" : ""} on the host."
  agents << "- **Before every commit:** `make test`, `make lint`#{frontend_checks} pass. `make audit` before a release."
  agents << "- **Small commits**, each with a short subject and a body that says what changed and why."
  agents << "- **New code comes with tests** (RSpec in `spec/`#{IS_SPA && USE_VITEST ? ", Vitest next to the React code in `app/javascript/src/`" : ""})."
  unless IS_MONO
    agents << "- **JSON API:** controllers in `app/controllers/api/v1/` inherit `Api::V1::BaseController` and use its error format"
    agents << "  (see the \"JSON API\" section of DEVELOPMENT.md)."
  end
  agents << "- **Secrets** (passwords, keys, tokens) only in `.env` (git-ignored) or Rails credentials: never in git or logs."
  agents << "- **Verify before saying it works:** run the relevant `make` command and report what was checked."
  agents << ""
  agents << "## Docs and when to update them"
  agents << ""
  agents << "The working docs in `docs/` are local (git-ignored). Their initial state is in `docs/templates/` (in git);"
  agents << "`make` recreates a missing one from it. Never commit `docs/*.md`."
  agents << ""
  agents << "| File | Purpose | Update |"
  agents << "|---|---|---|"
  agents << "| `docs/session_log.md` | Where each session stopped: \"How to continue\", then entries newest first (Done, Where we stopped, Next) | After every finished task; finish the entry at the end of a session. **Read its latest entry first when starting.** |"
  agents << "| `docs/phases.md` | Phases with status and checkbox steps, bugs and follow-ups | Check off steps when done; add new ones as they come up |"
  agents << "| `docs/decisions.md` | Index table (newest first) + Decision / Why / Alternatives / Consequences | When something is decided or changed; never delete, mark \"Replaced by D-xxx\" |"
  agents << "| `docs/plan.md` | Goal, scope, architecture, stack | When the goal, scope or architecture changes |"
  agents << ""
  agents << "- Record bugs, limitations and follow-ups in the docs when they are found, not only in chat or commit messages."
  agents << ""
  agents << "## Structure"
  agents << ""
  agents << "- `app/`, `config/`, `db/`, `spec/`: the Rails application and its RSpec tests"
  agents << "- `app/controllers/api/v1/`: the JSON API" unless IS_MONO
  agents << "- `app/javascript/src/`: the React + TypeScript app (Vite)" if IS_SPA
  agents << "- `app/views/`, `app/javascript/controllers/`, `app/assets/tailwind/`: pages, Stimulus, Tailwind" if IS_MONO
  agents << "- `docker-compose.yml`, `Dockerfile.dev`, `Makefile`, `bin/docker-env`: local development in Docker"
  agents << "- `Dockerfile`, `config/deploy.yml`, `.kamal/`: production image and Kamal deploy"
  agents << "- `.github/`: CI workflow and Dependabot"
  agents << "- `README.md` (overview), `DEVELOPMENT.md` (developer guide), `docs/` (working notes)"
  template_file "AGENTS.md", agents.join("\n") + "\n"

  template_file "CLAUDE.md", <<~MD
    # CLAUDE.md

    The project instructions live in AGENTS.md (shared with other AI coding tools):

    @AGENTS.md
  MD

  docs_templates = {
    "plan.md" => <<~MD,
      # Plan

      ## Goal
      (What this application is for and who uses it: fill in.)

      ## Scope
      - In scope: (fill in)
      - Not in scope: (fill in)

      ## Stack
      - #{stack}, #{DB_CHOICE}
      - Ruby #{CURRENT_RUBY_VERSION}, Rails #{CURRENT_RAILS_VERSION}#{IS_SPA ? ", Node.js #{node_version}" : ""}
      #{extras.empty? ? "" : "- Included: #{extras.join(", ")}"}
      - Everything runs in Docker (`make help`); CI on GitHub Actions; Kamal for deploys
    MD
    "phases.md" => <<~MD,
      # Phases

      Status: ✅ done · 🔄 in progress · ⏳ waiting · ⬜ not started

      | Phase | Status |
      |---|---|
      | 0. Project setup | 🔄 |
      | 1. (first feature: fill in) | ⬜ |

      ## Phase 0: Project setup
      - [x] Created with rails_template.rb (#{today})
      - [ ] `make up-d` and `make test-smoke` pass on this machine
      - [ ] Goal and scope written in `docs/plan.md`
      - [ ] GitHub repository: push, CI green, Dependabot security updates switched on (Settings → Code security)

      ## Phase 1: (fill in)
    MD
    "decisions.md" => <<~MD,
      # Decisions

      Newest first. Never delete a decision: mark it "Replaced by D-xxx" and add a new one.

      | ID | Date | Status | Decision |
      |---|---|---|---|
      | D-001 | #{today} | Accepted | Stack: #{stack}, #{DB_CHOICE} (created with rails_template.rb) |

      ---

      ### D-001: Stack (#{today})
      - **Decision:** #{stack}, #{DB_CHOICE}#{extras.empty? ? "" : "; included: #{extras.join(", ")}"}.
      - **Why:** (fill in)
      - **Alternatives:** (fill in)
      - **Consequences:** development in Docker only (`make`), see AGENTS.md.
    MD
    "session_log.md" => <<~MD,
      # Session log

      Where each working session stopped. Newest entry first.

      How to continue after a break:
      1. `make up-d` (prints the URLs), then read the latest entry below, `docs/phases.md` and `docs/plan.md`.
      2. Rules: AGENTS.md. Developer guide: DEVELOPMENT.md.

      ---

      ## #{today}

      **Done**
      - Project created with rails_template.rb: #{stack}, #{DB_CHOICE}.

      **Where we stopped:** fresh project.

      **Next**
      - `make up-d`, `make test-smoke`; write the goal and scope in `docs/plan.md`.
    MD
  }
  docs_templates.each do |name, content|
    template_file "docs/templates/#{name}", content
    template_file "docs/#{name}", content
  end

  append_to_file ".gitignore", <<~TEXT

    # Working docs: local only (their initial state is in docs/templates/, which is in git)
    /docs/*.md
  TEXT

  template_file "DEVELOPMENT.md", <<~MD
    # #{app_title} — Developer Guide

    > Generated by `rails_template.rb` · #{Time.now.strftime("%Y-%m-%d")}
    > App type: **#{APP_TYPE}** · Database: **#{DB_CHOICE}** · Development: **Docker only**

    ---

    ## Prerequisites

    | Tool        | Version  | Required for |
    |-------------|----------|--------------|
    | Docker (OrbStack / Docker Desktop) | >= 24 | Everything: Ruby, Node and the database run in containers |
    | Docker Compose | >= 2.20 | `docker compose` |
    | git, make | any | Clone, `make` commands |

    Nothing else is installed on the host (no Ruby, Node or database).

    ---

    ## Quick Start (Docker)

    1. Clone and enter the project:

    ```bash
    git clone <repo-url>
    cd #{app_name}
    ```

    2. Build and start all services (the first run creates `.env` with random passwords):

    ```bash
    make up-d
    ```

    It prints the local URLs. Host ports come from `.env` (`APP_PORT`, `DB_PORT`, ...) and are bound to
    127.0.0.1. If a port is already in use (e.g. by another project), the next free one is picked and saved
    in `.env`; `make urls` shows the current ones.

    > `.env` is created once. The database volume keeps the password it was created with: if you delete
    > `.env`, also run `make down-v` (deletes the database) before `make up-d`.

    3. Verify everything works — run smoke tests:

    ```bash
    make test-smoke
    #{IS_SPA && USE_VITEST ? "make frontend-test" : ""}
    ```

    Run `make help` for all commands.

    ---

    ## Docker Services

    Host ports come from `.env` (bound to 127.0.0.1); `make urls` prints the current ones.

    | Service    | Description                        | Host port (default) |
    |------------|------------------------------------|-------|
    | `web`      | Rails application                  | `APP_PORT` (3000)  |
    | `db`       | #{DB_CHOICE} database                    | #{DB_CHOICE == "PostgreSQL" ? "`DB_PORT` (5432)" : DB_CHOICE == "MySQL" ? "`DB_PORT` (3306)" : "—"}  |
    #{IS_SPA ? "| `vite`     | React frontend (HMR)               | `VITE_PORT` (#{vite_port})  |\n" : ""}#{IS_MONO ? "| `tailwind` | CSS watcher                        | —     |\n" : ""}#{USE_SIDEKIQ ? "| `sidekiq`  | Background job worker              | —     |\n| `redis`    | Sidekiq queue store                | `REDIS_PORT` (6379)  |\n" : ""}| `test`     | RSpec runner (profile: test)       | —     |

    ### Useful Docker commands

    Start all services in background:

    ```bash
    docker compose up -d
    ```

    View logs (all services):

    ```bash
    docker compose logs -f
    ```

    View logs for one service:

    ```bash
    docker compose logs -f web
    ```

    Restart a single service:

    ```bash
    docker compose restart web
    ```

    Stop all services:

    ```bash
    docker compose down
    ```

    Stop and remove volumes (full reset):

    ```bash
    docker compose down -v
    ```

    Rebuild images after Gemfile/package.json changes:

    ```bash
    docker compose build
    docker compose up --build
    ```

    Open a shell inside the web container:

    ```bash
    docker compose exec web bash
    ```

    Rails console:

    ```bash
    docker compose exec web bin/rails console
    ```

    Or for a one-off container:

    ```bash
    docker compose run --rm web bin/rails console
    ```

    ---

    #{db_setup_section}

    ---

    ## Testing

    After setup, run the smoke tests to verify everything is wired correctly.
    If all smoke tests pass, your project is ready for development.

    ### RSpec (backend) — via Docker

    Run ALL tests (prepares the test database first):

    ```bash
    docker compose --profile test run --rm test
    ```

    Run smoke tests only (recommended after fresh setup):

    ```bash
    docker compose run --rm -e RAILS_ENV=test web bash -c "bin/rails db:prepare && bundle exec rspec spec/smoke/ --format documentation"
    ```

    Run a specific file:

    ```bash
    docker compose run --rm web bash -c "RAILS_ENV=test bundle exec rspec spec/models/user_spec.rb"
    ```

    Run tests matching a tag:

    ```bash
    docker compose run --rm web bash -c "RAILS_ENV=test bundle exec rspec --tag smoke"
    ```

    #{IS_SPA && USE_VITEST ? <<~VITEST_SECTION
    ### Vitest (frontend) — via Docker

    Run ALL frontend tests:

    ```bash
    docker compose run --rm vite npm test -- --run
    ```

    Run smoke tests only:

    ```bash
    docker compose run --rm vite npm test -- --run src/tests/smoke/
    ```

    Run with coverage report:

    ```bash
    docker compose run --rm vite npm run test:coverage
    ```

    VITEST_SECTION
    : ""}

    ### Smoke test reference

    | File | What it proves |
    |------|---------------|
    | `spec/smoke/rails_smoke_spec.rb` | Rails boots, DB connected, `/health` returns 200 |
    | `spec/smoke/factory_bot_smoke_spec.rb` | FactoryBot + Faker wired correctly |
    #{IS_MONO ? "| `spec/smoke/frontend_smoke_spec.rb` | Layout has the importmap (Turbo, Stimulus) and Tailwind CSS; all linked assets are served |" : ""}
    #{IS_SPA && USE_VITEST ? "| `src/tests/smoke/app.smoke.test.tsx` | React renders, routing works |\n    | `src/tests/smoke/env.smoke.test.ts` | TypeScript + Vitest environment OK |" : ""}
    #{IS_SPA && USE_VITEST && USE_MSW ? "| `src/tests/smoke/msw.smoke.test.ts` | MSW intercepts HTTP requests |" : ""}
    #{IS_SPA && USE_VITEST && USE_ZUSTAND ? "| `src/tests/smoke/zustand.smoke.test.ts` | Zustand store mutates state |" : ""}

    ### Code quality

    #{DOCKER_SETUP ? "RuboCop — via Docker:\n\n    ```bash\n    docker compose run --rm web bundle exec rubocop\n    ```\n\n    Auto-fix safe offenses (Docker):\n\n    ```bash\n    docker compose run --rm web bundle exec rubocop -a\n    ```" : ""}


    #{DOCKER_SETUP ? "Security audit (Docker):\n\n    ```bash\n    docker compose run --rm web bundle exec brakeman --no-pager\n    ```\n\n    ```bash\n    docker compose run --rm web bundle exec bundler-audit check --update\n    ```" : ""}


    #{IS_SPA && DOCKER_SETUP ? "ESLint — via Docker:\n\n    ```bash\n    docker compose run --rm vite npm run lint\n    ```\n\n    Auto-fix (Docker):\n\n    ```bash\n    docker compose run --rm vite npm run lint:fix\n    ```" : ""}


    #{frontend_section}

    ---

    #{sidekiq_section}

    ## Generating resources

    Model + migration:

    ```bash
    docker compose run --rm web bin/rails generate model Post title:string body:text user:references
    ```

    Controller:

    ```bash
    docker compose run --rm web bin/rails generate controller Api::V1::Posts index show create update destroy
    ```

    Full scaffold (use sparingly):

    ```bash
    docker compose run --rm web bin/rails generate scaffold Post title:string body:text
    ```

    RSpec files for an existing model:

    ```bash
    docker compose run --rm web bin/rails generate rspec:model Post
    ```

    FactoryBot factory:

    ```bash
    docker compose run --rm web bin/rails generate factory_bot:model Post
    ```

    ---

    ## Environment variables

    See `.env.example` for the full list. Key variables:

    | Variable | Description |
    |----------|-------------|
    | `RAILS_ENV` | `development` / `test` / `production` |
    | `SECRET_KEY_BASE` | Rails secret (generate with `rails secret`) |
    #{DB_CHOICE != "SQLite" ? "| `DATABASE_HOST` | DB hostname (use `db` inside Docker) |\n| `DATABASE_USER` | DB username |\n| `DATABASE_PASSWORD` | DB password |\n" : ""}#{USE_SIDEKIQ ? "| `REDIS_URL` | Sidekiq Redis URL |\n" : ""}| `ALLOWED_ORIGINS` | Comma-separated CORS origins (production) |
    | `RAILS_MASTER_KEY` | Required for production encrypted credentials |

    ---

    ## CI/CD

    GitHub Actions workflow: `.github/workflows/ci.yml`

    | Job | Runs |
    |-----|------|
    | `ruby-tests` | bundler-audit, brakeman, rubocop, rspec |
    #{IS_SPA ? "| `frontend-tests` | npm audit (production deps), eslint, npm run build#{USE_PRETTIER ? ", prettier" : ""}#{USE_VITEST ? ", vitest" : ""} |" : ""}

    Triggers on push/PR to `main` and `develop`, daily at 05:00 UTC (new security advisories) and on demand
    (Actions → CI → Run workflow). Dependabot (`.github/dependabot.yml`) opens weekly update pull requests.

    ---

    #{IS_MONO ? "" : <<~API_SECTION}
    ## JSON API (/api/v1)

    Controllers live in `app/controllers/api/v1/` and inherit `Api::V1::BaseController` (JSON only, no sessions or
    CSRF). Routes go into the `namespace :api` / `namespace :v1` block in `config/routes.rb`, above the catch-all.

    ```bash
    make rails ARGS="generate controller api/v1/products index show --parent=Api::V1::BaseController"
    ```

    The generator adds its routes in their own `namespace :api` block at the top of `config/routes.rb`, which comes
    before the catch-all, so they work as they are. Errors have one format:

    ```json
    { "error": { "code": "validation_failed", "message": "Validation failed", "details": { "name": ["can't be blank"] } } }
    ```

    | Case | Status | `code` |
    |---|---|---|
    | `ActiveRecord::RecordNotFound` (e.g. `Product.find`) | 404 | `not_found` |
    | `params.require(...)` missing | 400 | `parameter_missing` |
    | `save!` / `create!` with invalid data | 422 | `validation_failed` (+ `details`) |
    | Unknown `/api/v1/...` path | 404 | `route_not_found` |

    Examples: `GET /api/v1/status`; tests in `spec/requests/api/v1/` and `spec/controllers/api/v1/`.

    ---

    API_SECTION
    ## Production deployment (Kamal)

    Kamal runs in its official Docker image through `make kamal ARGS="..."` (no Ruby needed on your computer; the
    image version matches `kamal` in Gemfile.lock). It uses your SSH agent for the server and this Docker for builds.

    Before the first deploy:

    1. Fill in `config/deploy.yml` (servers, registry, domain) and `.kamal/secrets`.
    2. Load your SSH key into the agent: `ssh-add` (check with `ssh-add -l`).
    3. If your registry needs a password: `export KAMAL_REGISTRY_PASSWORD=...` in the shell (passed through).

    | Command | What it does |
    |---|---|
    | `make kamal ARGS="setup"` | First deploy (installs Docker on the server, starts the app) |
    | `make kamal ARGS="deploy"` | Deploy an update |
    | `make kamal ARGS="rollback <version>"` | Roll back to an earlier version |
    | `make kamal ARGS="app logs -f"` | Follow the remote logs |
    | `make kamal ARGS="console"` | Remote Rails console (alias in `config/deploy.yml`) |
    | `make kamal ARGS="config"` | Print the merged configuration (a quick check of deploy.yml) |
  MD

  # The generated React files come from templates with conditional lines: format them once.
  run "npx prettier --write app/javascript --log-level warn", abort_on_failure: true if IS_SPA && USE_PRETTIER

  # ──────────────────────────────────────────────────────────────────────────
  # Verify the result — `rails new` keeps going when an install step fails,
  # so check the key files and that the app boots, and stop loudly if not.
  # ──────────────────────────────────────────────────────────────────────────
  required_files = %w[
    Gemfile.lock config/database.yml .rubocop.yml .env.example README.md DEVELOPMENT.md AGENTS.md CLAUDE.md
    docs/templates/plan.md docs/templates/phases.md docs/templates/decisions.md docs/templates/session_log.md
    docs/plan.md docs/phases.md docs/decisions.md docs/session_log.md
    spec/rails_helper.rb spec/smoke/rails_smoke_spec.rb app/controllers/health_controller.rb
    .github/workflows/ci.yml .github/dependabot.yml
  ]
  required_files += %w[Dockerfile Dockerfile.dev docker-compose.yml Makefile] if DOCKER_SETUP
  required_files += %w[config/importmap.rb app/javascript/application.js app/assets/tailwind/application.css spec/smoke/frontend_smoke_spec.rb] if IS_MONO
  required_files += %w[package.json package-lock.json vite.config.ts eslint.config.js app/javascript/src/main.tsx] if IS_SPA
  required_files += %w[app/controllers/api/v1/base_controller.rb app/controllers/api/v1/status_controller.rb] unless IS_MONO
  missing = required_files.reject { |f| File.exist?(f) }
  unless missing.empty?
    say "\n  ✗ Setup is incomplete, missing: #{missing.join(", ")}", :red
    say "    Look for errors in the output above.", :red
    exit 1
  end

  if File.read("README.md").include?("This README would normally document")
    say "\n  ✗ README.md is still the Rails placeholder.", :red
    exit 1
  end

  # Working docs local, their templates and AGENTS.md/CLAUDE.md in git (decision D-017)
  docs_ok = %w[plan phases decisions session_log].all? do |doc|
    system("git", "check-ignore", "-q", "docs/#{doc}.md") &&
      !system("git", "check-ignore", "-q", "docs/templates/#{doc}.md")
  end
  unless docs_ok && !system("git", "check-ignore", "-q", "AGENTS.md") && !system("git", "check-ignore", "-q", "CLAUDE.md")
    say "\n  ✗ docs/*.md must be git-ignored, docs/templates/*.md, AGENTS.md and CLAUDE.md must not.", :red
    exit 1
  end

  # .env.example must be committed: on a new computer `make` creates .env from it
  if system("git", "check-ignore", "-q", ".env.example")
    say "\n  ✗ .env.example is ignored by .gitignore, so a clone would not have it.", :red
    exit 1
  end

  # The CI workflow must be valid YAML with jobs, or GitHub silently never runs it
  ci_ok = begin
    workflow = YAML.load_file(".github/workflows/ci.yml")
    workflow.is_a?(Hash) && workflow["jobs"].is_a?(Hash) && !workflow["jobs"].empty?
  rescue Psych::Exception => e
    say "\n  ✗ .github/workflows/ci.yml is not valid YAML: #{e.message}", :red
    false
  end
  unless ci_ok
    say "\n  ✗ .github/workflows/ci.yml is not a valid workflow (no jobs).", :red
    exit 1
  end

  dependabot_ok = begin
    YAML.load_file(".github/dependabot.yml")["updates"].is_a?(Array)
  rescue Psych::Exception, NoMethodError
    false
  end
  unless dependabot_ok
    say "\n  ✗ .github/dependabot.yml is not valid (YAML with an updates list).", :red
    exit 1
  end

  # Boots the app and loads every autoloaded constant (e.g. a controller calling a missing method)
  rails_command "zeitwerk:check", abort_on_failure: true
  rails_command %(runner "ApplicationController; HealthController"), abort_on_failure: true

  # Files from other generators (e.g. devise:install) don't follow the omakase style:
  # apply RuboCop's safe autocorrections so a fresh app passes `make lint`.
  run "bin/rubocop -a --format quiet"

  # Git init — skip husky on initial commit (no code to lint yet)
  git :init
  git add: "."
  run 'HUSKY=0 git commit -m "chore: initial project setup from rails_template.rb"'

  say "\n" + "=" * 70
  say "  ✓ Application setup complete!"
  say "=" * 70

  say "\n\e[1m📦 Start:\e[0m"
  say "  cd #{app_name}"
  say "  make up-d          # creates .env (random passwords, free ports), starts everything, prints the URLs"
  say "\n\e[1m🧪 Verify:\e[0m"
  say "  make test-smoke"
  say "  make frontend-test" if IS_SPA && USE_VITEST
  say "\n\e[1m⚡ More:\e[0m make help     (test, lint, audit, console, db-console, logs, down, ...)"

  say "\n\e[1m📖 Full documentation:\e[0m DEVELOPMENT.md"
  say "\e[1m🔄 CI/CD:\e[0m .github/workflows/ci.yml"
  say "=" * 70 + "\n"
end
