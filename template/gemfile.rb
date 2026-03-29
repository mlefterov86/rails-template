# ──────────────────────────────────────────────────────────────────────────────
# Step 2: Gemfile
# ──────────────────────────────────────────────────────────────────────────────

# Remove default generated Gemfile — we write our own
remove_file "Gemfile"

create_file "Gemfile" do
  content = <<~RUBY
    # frozen_string_literal: true

    source "https://rubygems.org"

    ruby "#{CURRENT_RUBY_VERSION}"

    gem "rails", "~> #{CURRENT_RAILS_VERSION.split(".")[0..1].join(".")}"
    gem "propshaft"
    gem "#{DB_ADAPTER}"#{', "~> 1.1"' if DB_ADAPTER == "pg"}
    gem "puma", ">= 5.0"
    gem "bootsnap", require: false
    gem "kamal", require: false
    gem "thruster", require: false
    gem "image_processing", "~> 1.2"
    #{IS_MONO ? 'gem "jbuilder"' : '# gem "jbuilder"  # uncomment if needed'}
    gem "tzinfo-data", platforms: %i[windows jruby]

    # DB-backed adapters for cache / jobs / cable
    gem "solid_cache"
    gem "solid_cable"
  RUBY

  # solid_queue is always included so `rails solid_queue:install` doesn't fail
  # during the default post-generation steps. When Sidekiq is chosen, it
  # replaces solid_queue as the Active Job backend via config.
  content += %(    gem "solid_queue"\n)

  unless IS_MONO
    content += "\n    # CORS (API/SPA cross-origin requests)\n    gem \"rack-cors\"\n"
  end
  content += "\n    # Safe migrations\n    gem \"strong_migrations\"\n"

  if IS_MONO
    content += <<~RUBY

      # Hotwire (monolith only)
      gem "turbo-rails"
      gem "stimulus-rails"
      gem "tailwindcss-rails"
    RUBY
  end

  content += "\n    gem \"ransack\"\n" if USE_RANSACK
  content += "\n    gem \"kaminari\"\n" if USE_PAGINATION
  content += "\n    gem \"devise\"\n" if USE_AUTH
  content += "\n    gem \"jsonapi-serializer\"\n" if USE_SERIALIZER
  content += "\n    gem \"sidekiq\"\n" if USE_SIDEKIQ

  content += <<~RUBY

    # Load .env file automatically in development/test
    gem "dotenv-rails", groups: [:development, :test]

    group :development, :test do
      gem "debug", platforms: %i[mri windows], require: "debug/prelude"
      gem "bundler-audit", require: false
      gem "brakeman", require: false
      gem "rubocop", require: false
      gem "rubocop-rails", require: false
      gem "rubocop-rspec", require: false
      gem "rubocop-performance", require: false
      gem "rspec-rails", "~> 7.0"
      gem "factory_bot_rails"
      gem "faker"
    end

    group :test do
      gem "shoulda-matchers", "~> 6.0"
      gem "database_cleaner-active_record"
      gem "webmock"
    end

    #{IS_API ? "" : "group :development do\n      gem \"web-console\"\n    end"}
  RUBY

  content
end
