# frozen_string_literal: true

# =============================================================================
# bootstrap/new_app.rb — runs INSIDE the bootstrap container (started by ./new-app)
# =============================================================================
# Asks the questions that decide the `rails new` flags (app type, database, Docker
# base image), then runs `rails new` with rails_template.rb. The template asks the
# remaining questions (optional gems, frontend packages).
#
# Paths inside the container:
#   /template  this repository (read-only)
#   /apps      the parent directory of the new app on the host
#
# Every question can be answered with an ENV variable (non-interactive runs):
#   TEMPLATE_APP_TYPE, TEMPLATE_DB, TEMPLATE_DOCKER_BASE, TEMPLATE_CONFIRM=yes, ...
#   TEMPLATE_DEFAULTS=yes uses the default for everything that is not set.
# =============================================================================

require "tty-prompt"

$stdout.sync = true # keep output in order when there is no terminal

TEMPLATE = "/template/rails_template.rb"
APPS_DIR = "/apps"

APP_TYPES = [
  ["API Only",                         "Rails backend only — pure JSON API, no frontend. Best for microservices or a separate frontend repo."],
  ["Monolith (Rails-native frontend)", "Rails + Hotwire (Turbo + Stimulus) + Tailwind. Server-rendered HTML."],
  ["SPA (React + Vite frontend)",      "Rails API + React/TypeScript frontend served by Vite. Rich interactive UIs."],
].freeze

DATABASES = [
  ["PostgreSQL", "Recommended. JSON columns, full-text search, UUID keys. The Rails standard."],
  ["MySQL",      "Solid performance, widely used. Good if your team already knows it."],
  ["SQLite",     "Zero config, single file. Prototypes and development only."],
].freeze

# Only the development image (Dockerfile.dev) uses this choice; the production Dockerfile is always -slim.
DOCKER_BASES = [
  ["slim",   "Debian with only what the app needs (~200MB). Recommended; the only one tested."],
  ["full",   "Full Debian with many tools preinstalled (~1GB). Handy for poking around in the container; slower to build."],
  ["alpine", "Alpine Linux (~60MB). Smallest, but native gems (pg, nokogiri) may fail to build. Not tested."],
].freeze

PROMPT = TTY::Prompt.new(interrupt: :exit)

def fail!(message)
  warn "\e[31m  ✗ #{message}\e[0m"
  exit 1
end

def interactive?
  $stdin.tty?
end

def use_defaults?
  %w[1 y yes true].include?(ENV["TEMPLATE_DEFAULTS"].to_s.strip.downcase)
end

# Choice from [label, description] pairs; ENV value (if set) must be one of the labels.
def pick(question, choices, key:)
  labels = choices.map(&:first)
  value = ENV["TEMPLATE_#{key}"].to_s.strip
  unless value.empty?
    fail!("TEMPLATE_#{key}=#{value.inspect} is not one of: #{labels.join(" | ")}") unless labels.include?(value)
    puts "  #{question} #{value} (TEMPLATE_#{key})"
    return value
  end
  if use_defaults?
    puts "  #{question} #{labels.first} (default)"
    return labels.first
  end
  fail!("No terminal to ask \"#{question}\": set TEMPLATE_#{key} (or TEMPLATE_DEFAULTS=yes).") unless interactive?

  menu = choices.each_with_object({}) { |(label, desc), h| h["#{label}\n     \e[90m#{desc}\e[0m"] = label }
  PROMPT.select("\n#{question}", menu, cycle: true, show_help: :always)
end

def confirm_action
  value = ENV["TEMPLATE_CONFIRM"].to_s.strip.downcase
  return :proceed if %w[1 y yes true].include?(value) || use_defaults?
  return :cancel if %w[0 n no false].include?(value)
  fail!("No terminal to confirm: set TEMPLATE_CONFIRM=yes (or TEMPLATE_DEFAULTS=yes).") unless interactive?

  PROMPT.select("\nWhat would you like to do?", cycle: true) do |menu|
    menu.choice "Proceed — create the app", :proceed
    menu.choice "Start over — re-pick options", :restart
    menu.choice "Cancel", :cancel
  end
end

# ── App name (validated by ./new-app as well) ──────────────────────────────────

app_name = ARGV[0].to_s.strip
fail!("Usage: new_app.rb APP_NAME") if app_name.empty?
fail!("App name '#{app_name}' is invalid: lowercase letters, numbers, underscores; must start with a letter.") unless app_name.match?(/\A[a-z][a-z0-9_]*\z/)
app_path = File.join(APPS_DIR, app_name)
fail!("#{app_name} already exists.") if File.exist?(app_path)
fail!("Template not found at #{TEMPLATE}.") unless File.exist?(TEMPLATE)

rails_version = `rails -v`.strip.sub(/\ARails\s*/, "")

puts ""
puts "=" * 70
puts "  \e[1mRails App Creator\e[0m (in Docker)"
puts "  Ruby #{RUBY_VERSION} / Rails #{rails_version} / Node #{`node -v`.strip}"
puts "=" * 70
puts "  → \e[32m#{app_name}\e[0m"

# ── Questions that decide the `rails new` flags (loop allows "Start over") ──────

app_type = db_choice = docker_base = nil
rails_flags = []

loop do
  app_type    = pick("What type of application?", APP_TYPES, key: "APP_TYPE")
  db_choice   = pick("Which database?", DATABASES, key: "DB")
  docker_base = pick("Which base image for the development container (Dockerfile.dev)? The production Dockerfile always uses slim.", DOCKER_BASES, key: "DOCKER_BASE")

  rails_flags = ["-d", { "PostgreSQL" => "postgresql", "MySQL" => "mysql", "SQLite" => "sqlite3" }.fetch(db_choice)]
  case app_type
  when "API Only"                         then rails_flags << "--api"
  when "Monolith (Rails-native frontend)" then rails_flags.push("--css", "tailwind")
  when "SPA (React + Vite frontend)"      then rails_flags.push("--skip-hotwire", "--skip-javascript")
  end
  rails_flags.push("-m", TEMPLATE)

  puts ""
  puts "─" * 70
  puts "  \e[1mSummary\e[0m"
  puts "─" * 70
  puts "  App name:     \e[32m#{app_name}\e[0m"
  puts "  App type:     #{app_type}"
  puts "  Database:     #{db_choice}"
  puts "  Dev image:    #{docker_base} (production Dockerfile: slim)"
  puts "  \e[90mCommand: rails new #{app_name} #{rails_flags.join(" ")}\e[0m"
  puts "─" * 70

  case confirm_action
  when :proceed then break
  when :cancel
    puts "\n  \e[31mCancelled.\e[0m"
    exit 0
  else
    puts "\n  \e[33mStarting over...\e[0m"
    # In "start over" the ENV answers would repeat the same choices: ask instead
    %w[APP_TYPE DB DOCKER_BASE].each { |k| ENV.delete("TEMPLATE_#{k}") }
  end
end

# ── rails new (the template asks the remaining questions) ─────────────────────

env = {
  "TEMPLATE_SETUP_MODE"  => "Docker only",
  "TEMPLATE_DOCKER_BASE" => docker_base,
  "TEMPLATE_APP_TYPE"    => app_type,
  "TEMPLATE_DB"          => db_choice,
  "TEMPLATE_CONFIRM"     => "yes", # already confirmed above
}

puts "\n  \e[32mCreating #{app_name}...\e[0m\n\n"
Dir.chdir(APPS_DIR)
success = system(env, "rails", "new", app_name, *rails_flags)

# Files created in the container belong to root: give them to the host user (matters on Linux)
uid = ENV["HOST_UID"].to_s
gid = ENV["HOST_GID"].to_s
system("chown", "-R", "#{uid}:#{gid}", app_path) if File.exist?(app_path) && uid.match?(/\A\d+\z/) && gid.match?(/\A\d+\z/)

fail!("rails new failed: see the output above.") unless success

puts ""
puts "  \e[32m✓ Done!\e[0m Next:"
puts "    cd #{ENV.fetch("HOST_APP_PATH", app_name)}"
puts "    make up-d          # creates .env, starts everything, prints the URLs"
puts "    make test-smoke"
