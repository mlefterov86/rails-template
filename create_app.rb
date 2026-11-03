#!/bin/sh
# Bootstrap: check Ruby is installed, then re-exec as Ruby
if ! command -v ruby >/dev/null 2>&1; then
  echo ""
  echo "  ❌ Ruby is not installed."
  echo ""
  echo "  Install it via one of:"
  echo "    rbenv:   rbenv install 3.4.5 && rbenv global 3.4.5"
  echo "    asdf:    asdf install ruby 3.4.5 && asdf global ruby 3.4.5"
  echo "    mise:    mise use ruby@3.4.5"
  echo "    brew:    brew install ruby"
  echo "    system:  apt install ruby / dnf install ruby"
  echo ""
  exit 1
fi
exec ruby "$0" "$@"

#!ruby
# frozen_string_literal: true

# =============================================================================
# create_app.rb — Interactive wrapper for rails_template.rb
# =============================================================================
# Asks key questions BEFORE running `rails new` so it can pass the correct
# flags (--api, --skip-hotwire, -d postgresql, etc.) automatically.
#
# The answers are forwarded to the template via ENV vars so it skips those
# prompts and only asks about optional packages (frontend extras, backend gems).
#
# Usage:
#   ruby create_app.rb
#   ruby create_app.rb my_app_name
# =============================================================================

# ── TTY::Prompt setup ────────────────────────────────────────────────────────

begin
  require "tty-prompt"
rescue LoadError
  puts "  Installing tty-prompt..."
  Gem.install("tty-prompt", ">= 0.23") rescue system("gem install tty-prompt --quiet")
  Gem.clear_paths
  require "tty-prompt"
end

PROMPT = TTY::Prompt.new(interrupt: :exit)

# ── Helpers ──────────────────────────────────────────────────────────────────

def pick(question, choices_with_desc)
  choices_map = choices_with_desc.each_with_object({}) do |(label, desc), hash|
    display = "#{label}\n     \e[90m#{desc}\e[0m"
    hash[display] = label
  end
  PROMPT.select("\n#{question}", choices_map, cycle: true, show_help: :always)
end

# ── Resolve template path (same directory as this script) ────────────────────

SCRIPT_DIR  = File.dirname(File.expand_path(__FILE__))
TEMPLATE    = File.join(SCRIPT_DIR, "rails_template.rb")

unless File.exist?(TEMPLATE)
  puts "\e[31m  ❌ Template not found at: #{TEMPLATE}\e[0m"
  exit 1
end

# ── Detect versions ──────────────────────────────────────────────────────────

ruby_version  = RUBY_VERSION
rails_version = `ruby -e 'require "rails/version"; print Rails::VERSION::STRING' 2>/dev/null`.strip
rails_version = `rails -v 2>/dev/null`.strip.sub(/.*Rails\s*/, "") if rails_version.empty?

if rails_version.empty?
  puts "\e[31m  ❌ Rails not found. Install with: gem install rails\e[0m"
  exit 1
end

# ── Banner ───────────────────────────────────────────────────────────────────

puts ""
puts "=" * 70
puts "  \e[1mRails App Creator\e[0m"
puts "  Ruby #{ruby_version} / Rails #{rails_version}"
puts "=" * 70

# ── App name ─────────────────────────────────────────────────────────────────

# App name — accepts "my_app" or "path/to/my_app" (auto-splits into dir + name)
raw_input = ARGV[0] || PROMPT.ask("\nApp name or path (e.g. my_app, ~/projects/my_app):") do |q|
  q.required true, "App name is required"
end

# Split input into directory + app name, strip whitespace from all parts
raw_input = raw_input.to_s.strip

if raw_input.include?("/")
  target_dir = File.expand_path(File.dirname(raw_input)).strip
  app_name   = File.basename(raw_input).strip
else
  target_dir = Dir.pwd
  app_name   = raw_input.strip
end

# Validate app name
unless app_name.match?(/\A[a-z][a-z0-9_]*\z/)
  puts "\e[31m  App name '#{app_name}' is invalid. Only lowercase letters, numbers, underscores. Must start with a letter.\e[0m"
  exit 1
end

# Ensure target directory exists
unless File.directory?(target_dir)
  if PROMPT.yes?("  Directory #{target_dir} does not exist. Create it?")
    require "fileutils"
    FileUtils.mkdir_p(target_dir)
    puts "  \e[32mCreated #{target_dir}\e[0m"
  else
    puts "\n  \e[31mCancelled.\e[0m"
    exit 0
  end
end

app_path = File.join(target_dir, app_name)
puts "  → \e[32m#{app_name}\e[0m in #{target_dir}"

# ── Configuration loop — allows "Start over" from the summary ────────────────

# Declare outside loop so they're accessible after `break`
setup_mode = docker_base = app_type = db_choice = nil
rails_flags = []

loop do
  # ── Setup mode ─────────────────────────────────────────────────────────────

  setup_mode = pick "Where will you develop?", [
    ["Local only",            "Gems and commands run directly on your machine. Faster iteration, requires Ruby + DB installed locally."],
    ["Docker only",           "Everything runs in containers. Zero host deps — ideal for onboarding and CI. Generates a Makefile."],
    ["Both (local + Docker)", "Local dev with Docker for DB and services. Most flexible — run commands either way."],
  ]

  # ── Docker base image ──────────────────────────────────────────────────────

  docker_base = "slim"
  if setup_mode != "Local only"
    docker_base = pick "Which Docker base image for Ruby?", [
      ["slim",   "Debian without extras (~200MB). Recommended — small image, no issues with native gems."],
      ["full",   "Full Debian (~1GB). Everything pre-installed. Convenient for debugging, heavy for production."],
      ["alpine", "Alpine Linux (~60MB). Smallest, but musl libc can break native gems (pg, nokogiri). Avoid for production."],
    ]
  end

  # ── App type ───────────────────────────────────────────────────────────────

  app_type = pick "What type of application?", [
    ["API Only",                         "Rails backend only — pure JSON API, no frontend. Best for microservices or separate frontend repo."],
    ["Monolith (Rails-native frontend)", "Rails + Hotwire (Turbo + Stimulus) + Tailwind. Classic approach — server-rendered HTML."],
    ["SPA (React + Vite frontend)",      "Rails API + separate React/TypeScript frontend served by Vite. Rich interactive UIs."],
  ]

  # ── Database ───────────────────────────────────────────────────────────────

  db_choice = pick "Which database?", [
    ["PostgreSQL", "Recommended. JSON columns, full-text search, UUID keys. The Rails standard."],
    ["MySQL",      "Solid performance, widely used. Good if your team already knows it."],
    ["SQLite",     "Zero config, single file. Prototypes and development only."],
  ]

  # ── Build rails new flags ──────────────────────────────────────────────────

  rails_flags = []

  case db_choice
  when "PostgreSQL" then rails_flags.push("-d", "postgresql")
  when "MySQL"      then rails_flags.push("-d", "mysql")
  when "SQLite"     then rails_flags.push("-d", "sqlite3")
  end

  rails_flags.push("--api") if app_type == "API Only"
  rails_flags.push("--css", "tailwind") if app_type == "Monolith (Rails-native frontend)"

  if app_type == "SPA (React + Vite frontend)"
    rails_flags.push("--skip-hotwire", "--skip-javascript")
  end

  rails_flags.push("-m", TEMPLATE)

  # ── Summary ────────────────────────────────────────────────────────────────

  puts ""
  puts "─" * 70
  puts "  \e[1mSummary\e[0m"
  puts "─" * 70
  puts "  App name:     \e[32m#{app_name}\e[0m"
  puts "  Directory:    #{target_dir}" unless target_dir == Dir.pwd
  puts "  Setup mode:   #{setup_mode}"
  puts "  Docker base:  #{docker_base}"
  puts "  App type:     #{app_type}"
  puts "  Database:     #{db_choice}"
  puts ""
  cmd = "rails new #{app_path} #{rails_flags.join(" ")}"
  puts "  \e[90mCommand: #{cmd}\e[0m"
  puts "─" * 70

  action = PROMPT.select("\nWhat would you like to do?", cycle: true) do |menu|
    menu.choice "Proceed — create the app",  :proceed
    menu.choice "Start over — re-pick options", :restart
    menu.choice "Cancel",                     :cancel
  end

  case action
  when :proceed then break
  when :cancel
    puts "\n  \e[31mCancelled.\e[0m"
    exit 0
  when :restart
    puts "\n  \e[33mStarting over...\e[0m\n"
    next
  end
end

# ── Run rails new ────────────────────────────────────────────────────────────

puts ""
puts "  \e[32mCreating #{app_name} in #{target_dir}...\e[0m"
puts ""

env = {
  "TEMPLATE_SETUP_MODE"  => setup_mode,
  "TEMPLATE_DOCKER_BASE" => docker_base,
  "TEMPLATE_APP_TYPE"    => app_type,
  "TEMPLATE_DB"          => db_choice,
}

success = system(env, "rails", "new", app_path, *rails_flags)

puts ""
if success
  puts "  \e[32m✓ Done!\e[0m cd #{app_path} && cat DEVELOPMENT.md"
else
  puts "  \e[31m✗ rails new failed. Check the output above.\e[0m"
  exit 1
end
