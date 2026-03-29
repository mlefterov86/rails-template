# frozen_string_literal: true

# Unit test for template/gemfile.rb
# We simulate the template context by defining the constants it expects,
# then eval the file content and capture what `create_file` would generate.

RSpec.describe 'template/gemfile.rb' do
  let(:gemfile_template) { File.read(File.join(TEMPLATE_ROOT, 'template', 'gemfile.rb')) }

  # Capture what create_file would produce
  def generate_gemfile(config)
    captured_content = nil

    # Define a mock context that captures the Gemfile content
    context = Object.new

    # Stub template helper methods
    context.define_singleton_method(:remove_file) { |_| nil }
    context.define_singleton_method(:create_file) { |_, &block| captured_content = block.call }

    # Set constants from config
    stub_const('CURRENT_RUBY_VERSION', config.fetch(:ruby_version, '3.4.5'))
    stub_const('CURRENT_RAILS_VERSION', config.fetch(:rails_version, '8.1.3'))
    stub_const('DB_ADAPTER', config.fetch(:db_adapter, 'pg'))
    stub_const('IS_API', config.fetch(:is_api, false))
    stub_const('IS_SPA', config.fetch(:is_spa, false))
    stub_const('IS_MONO', config.fetch(:is_mono, false))
    stub_const('USE_RANSACK', config.fetch(:use_ransack, false))
    stub_const('USE_PAGINATION', config.fetch(:use_pagination, false))
    stub_const('USE_AUTH', config.fetch(:use_auth, false))
    stub_const('USE_SERIALIZER', config.fetch(:use_serializer, false))
    stub_const('USE_SIDEKIQ', config.fetch(:use_sidekiq, false))

    context.instance_eval(gemfile_template)
    captured_content
  end

  describe 'core gems' do
    let(:content) { generate_gemfile(is_api: true) }

    it 'includes rails with pessimistic major.minor constraint' do
      expect(content).to include('gem "rails", "~> 8.1"')
    end

    it 'includes the correct Ruby version' do
      expect(content).to include('ruby "3.4.5"')
    end

    it 'includes puma' do
      expect(content).to include('gem "puma"')
    end

    it 'includes propshaft' do
      expect(content).to include('gem "propshaft"')
    end

    it 'includes bootsnap' do
      expect(content).to include('gem "bootsnap"')
    end

    it 'includes solid_cache and solid_cable' do
      expect(content).to include('gem "solid_cache"')
      expect(content).to include('gem "solid_cable"')
    end

    it 'always includes solid_queue (even with Sidekiq)' do
      with_sidekiq = generate_gemfile(is_api: true, use_sidekiq: true)
      expect(with_sidekiq).to include('gem "solid_queue"')
    end

    it 'includes strong_migrations' do
      expect(content).to include('gem "strong_migrations"')
    end

    it 'includes dotenv-rails' do
      expect(content).to include('gem "dotenv-rails"')
    end
  end

  describe 'database adapters' do
    it 'uses pg for PostgreSQL' do
      content = generate_gemfile(db_adapter: 'pg')
      expect(content).to include('gem "pg"')
    end

    it 'uses mysql2 for MySQL' do
      content = generate_gemfile(db_adapter: 'mysql2')
      expect(content).to include('gem "mysql2"')
    end

    it 'uses sqlite3 for SQLite' do
      content = generate_gemfile(db_adapter: 'sqlite3')
      expect(content).to include('gem "sqlite3"')
    end
  end

  describe 'API mode' do
    let(:content) { generate_gemfile(is_api: true) }

    it 'includes rack-cors' do
      expect(content).to include('gem "rack-cors"')
    end

    it 'comments out jbuilder' do
      expect(content).to include('# gem "jbuilder"')
    end

    it 'does not include web-console' do
      expect(content).not_to include('gem "web-console"')
    end

    it 'does not include Hotwire gems' do
      expect(content).not_to include('gem "turbo-rails"')
      expect(content).not_to include('gem "stimulus-rails"')
    end
  end

  describe 'Monolith mode' do
    let(:content) { generate_gemfile(is_mono: true) }

    it 'includes Hotwire gems' do
      expect(content).to include('gem "turbo-rails"')
      expect(content).to include('gem "stimulus-rails"')
      expect(content).to include('gem "tailwindcss-rails"')
    end

    it 'includes jbuilder' do
      expect(content).to include('gem "jbuilder"')
      expect(content).not_to include('# gem "jbuilder"')
    end

    it 'does not include rack-cors' do
      expect(content).not_to include('gem "rack-cors"')
    end

    it 'includes web-console' do
      expect(content).to include('gem "web-console"')
    end
  end

  describe 'SPA mode' do
    let(:content) { generate_gemfile(is_spa: true) }

    it 'includes rack-cors' do
      expect(content).to include('gem "rack-cors"')
    end

    it 'does not include Hotwire gems' do
      expect(content).not_to include('gem "turbo-rails"')
    end
  end

  describe 'optional gems' do
    it 'includes ransack when selected' do
      content = generate_gemfile(use_ransack: true)
      expect(content).to include('gem "ransack"')
    end

    it 'excludes ransack when not selected' do
      content = generate_gemfile(use_ransack: false)
      expect(content).not_to include('gem "ransack"')
    end

    it 'includes kaminari when selected' do
      content = generate_gemfile(use_pagination: true)
      expect(content).to include('gem "kaminari"')
    end

    it 'includes devise when selected' do
      content = generate_gemfile(use_auth: true)
      expect(content).to include('gem "devise"')
    end

    it 'includes jsonapi-serializer when selected' do
      content = generate_gemfile(use_serializer: true)
      expect(content).to include('gem "jsonapi-serializer"')
    end

    it 'includes sidekiq when selected' do
      content = generate_gemfile(use_sidekiq: true)
      expect(content).to include('gem "sidekiq"')
    end
  end

  describe 'testing gems (always included)' do
    let(:content) { generate_gemfile(is_api: true) }

    it 'includes rspec-rails' do
      expect(content).to include('gem "rspec-rails"')
    end

    it 'includes factory_bot_rails' do
      expect(content).to include('gem "factory_bot_rails"')
    end

    it 'includes faker' do
      expect(content).to include('gem "faker"')
    end

    it 'includes shoulda-matchers' do
      expect(content).to include('gem "shoulda-matchers"')
    end

    it 'includes database_cleaner' do
      expect(content).to include('gem "database_cleaner-active_record"')
    end

    it 'includes webmock' do
      expect(content).to include('gem "webmock"')
    end
  end

  describe 'security/quality gems (always included)' do
    let(:content) { generate_gemfile(is_api: true) }

    it 'includes rubocop + extensions' do
      expect(content).to include('gem "rubocop"')
      expect(content).to include('gem "rubocop-rails"')
      expect(content).to include('gem "rubocop-rspec"')
      expect(content).to include('gem "rubocop-performance"')
    end

    it 'includes brakeman' do
      expect(content).to include('gem "brakeman"')
    end

    it 'includes bundler-audit' do
      expect(content).to include('gem "bundler-audit"')
    end
  end
end
