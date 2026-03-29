# frozen_string_literal: true

require 'tmpdir'
require 'fileutils'
require 'json'

# Integration tests — actually run `rails new` with the template.
# Each describe block generates the project ONCE in before(:all),
# then all tests in that block verify the generated output.
#
# Run:   RUN_INTEGRATION=1 bundle exec rspec spec/integration/ --format documentation
# Skip:  bundle exec rspec --tag ~integration

RSpec.describe 'Full project setup', :integration do
  # Shared helper: run rails new once and return the project path.
  # Called from before(:all) — runs only once per describe block.
  def self.generate_project(name, env_vars)
    dir = Dir.mktmpdir('rails-template-test-')
    project_path = File.join(dir, name)
    template_path = File.join(TEMPLATE_ROOT, 'rails_template.rb')

    env = {
      'TEMPLATE_SETUP_MODE' => 'Docker only',
      'TEMPLATE_DOCKER_BASE' => 'slim',
      'TEMPLATE_DB' => 'PostgreSQL',
      'TEMPLATE_NON_INTERACTIVE' => '1'
    }.merge(env_vars)

    db_map = { 'PostgreSQL' => 'postgresql', 'MySQL' => 'mysql', 'SQLite' => 'sqlite3' }
    db_flag = db_map.fetch(env['TEMPLATE_DB'], 'postgresql')

    flags = ['-d', db_flag, '-m', template_path]
    flags.unshift('--api') if env['TEMPLATE_APP_TYPE'] == 'API Only'
    flags.unshift('--skip-hotwire', '--skip-javascript') if env['TEMPLATE_APP_TYPE'] == 'SPA (React + Vite frontend)'

    log_file = File.join(dir, "#{name}_setup.log")
    cmd = "rails new #{project_path} #{flags.join(' ')}"

    label = "#{env['TEMPLATE_APP_TYPE']} + #{env['TEMPLATE_DB']}"
    $stderr.write "\n    \e[33m⏳ Generating #{name} (#{label})...\e[0m"
    $stderr.flush
    start = Time.now

    result = Bundler.with_unbundled_env do
      system(env, cmd, %i[out err] => log_file)
    end

    elapsed = (Time.now - start).round(1)

    unless result
      warn " \e[31mFAILED\e[0m (#{elapsed}s)"
      log = File.exist?(log_file) ? File.read(log_file).lines.last(30).join : 'no log'
      raise "rails new failed for #{name}:\n#{log}"
    end

    warn " \e[32mOK\e[0m (#{elapsed}s)"
    project_path
  end

  # ── API Only + PostgreSQL ────────────────────────────────────────────────

  describe 'API Only + PostgreSQL' do
    before(:all) do
      skip 'Set RUN_INTEGRATION=1 to run' unless ENV['RUN_INTEGRATION']
      @project_path = self.class.generate_project('test_api', {
                                                    'TEMPLATE_APP_TYPE' => 'API Only',
                                                    'TEMPLATE_DB' => 'PostgreSQL'
                                                  })
    end

    after(:all) { FileUtils.rm_rf(File.dirname(@project_path)) if @project_path }

    it 'generates Gemfile with pg adapter' do
      expect(File.read(File.join(@project_path, 'Gemfile'))).to include('gem "pg"')
    end

    it 'generates API-mode ApplicationController' do
      expect(File.read(File.join(@project_path, 'app/controllers/application_controller.rb'))).to include('ActionController::API')
    end

    it 'generates HealthController inheriting ApplicationController' do
      expect(File.read(File.join(@project_path,
                                 'app/controllers/health_controller.rb'))).to include('class HealthController < ApplicationController')
    end

    it 'generates health route' do
      expect(File.read(File.join(@project_path, 'config/routes.rb'))).to include('get "/health"')
    end

    it 'generates database.yml with ENV vars' do
      db_config = File.read(File.join(@project_path, 'config/database.yml'))
      expect(db_config).to include('DATABASE_HOST')
      expect(db_config).to include('DATABASE_USER')
      expect(db_config).to include('DATABASE_PASSWORD')
    end

    it 'generates docker-compose.yml' do
      expect(File.exist?(File.join(@project_path, 'docker-compose.yml'))).to be true
    end

    it 'generates Dockerfile and Dockerfile.dev' do
      expect(File.exist?(File.join(@project_path, 'Dockerfile'))).to be true
      expect(File.exist?(File.join(@project_path, 'Dockerfile.dev'))).to be true
    end

    it 'generates Makefile' do
      expect(File.exist?(File.join(@project_path, 'Makefile'))).to be true
    end

    it 'generates DEVELOPMENT.md' do
      expect(File.exist?(File.join(@project_path, 'DEVELOPMENT.md'))).to be true
    end

    it 'generates RSpec smoke tests' do
      expect(File.exist?(File.join(@project_path, 'spec/smoke/rails_smoke_spec.rb'))).to be true
      expect(File.exist?(File.join(@project_path, 'spec/smoke/factory_bot_smoke_spec.rb'))).to be true
    end

    it 'generates .env.example with SECRET_KEY_BASE' do
      env_file = File.read(File.join(@project_path, '.env.example'))
      secret = env_file[/SECRET_KEY_BASE=(.+)/, 1]
      expect(secret.to_s.length).to be > 10
    end

    it 'generates .rubocop.yml' do
      rubocop = File.read(File.join(@project_path, '.rubocop.yml'))
      expect(rubocop).to include('rubocop-rails')
      expect(rubocop).to include('rubocop-rspec')
    end

    it 'generates .gitattributes' do
      expect(File.exist?(File.join(@project_path, '.gitattributes'))).to be true
    end

    it 'generates .tool-versions' do
      expect(File.read(File.join(@project_path, '.tool-versions'))).to include('ruby')
    end

    it 'generates CORS initializer for API mode' do
      expect(File.exist?(File.join(@project_path, 'config/initializers/cors.rb'))).to be true
    end

    it 'does not generate Hotwire gems in Gemfile' do
      expect(File.read(File.join(@project_path, 'Gemfile'))).not_to include('gem "turbo-rails"')
    end

    it 'generates CI workflow' do
      ci = File.read(File.join(@project_path, '.github/workflows/ci.yml'))
      expect(ci).to include('ruby-tests')
      expect(ci).to include('rspec')
    end

    it 'has a valid git repository with initial commit' do
      result = `cd #{@project_path} && git log --oneline 2>&1`.strip
      expect(result).to include('initial project setup')
    end
  end

  # ── SPA + PostgreSQL ─────────────────────────────────────────────────────

  describe 'SPA + PostgreSQL' do
    before(:all) do
      skip 'Set RUN_INTEGRATION=1 to run' unless ENV['RUN_INTEGRATION']
      @project_path = self.class.generate_project('test_spa', {
                                                    'TEMPLATE_APP_TYPE' => 'SPA (React + Vite frontend)',
                                                    'TEMPLATE_DB' => 'PostgreSQL'
                                                  })
    end

    after(:all) { FileUtils.rm_rf(File.dirname(@project_path)) if @project_path }

    it 'generates package.json with React' do
      pkg = JSON.parse(File.read(File.join(@project_path, 'package.json')))
      expect(pkg['dependencies']).to have_key('react')
      expect(pkg['dependencies']).to have_key('react-dom')
      expect(pkg['dependencies']).to have_key('react-router-dom')
    end

    it 'generates vite.config.ts' do
      expect(File.read(File.join(@project_path, 'vite.config.ts'))).to include('defineConfig')
    end

    it 'generates tsconfig files' do
      expect(File.exist?(File.join(@project_path, 'tsconfig.json'))).to be true
      expect(File.exist?(File.join(@project_path, 'tsconfig.app.json'))).to be true
    end

    it 'generates React app scaffold' do
      expect(File.exist?(File.join(@project_path, 'app/javascript/src/App.tsx'))).to be true
      expect(File.exist?(File.join(@project_path, 'app/javascript/src/main.tsx'))).to be true
      expect(File.exist?(File.join(@project_path, 'app/javascript/index.html'))).to be true
    end

    it 'generates eslint config' do
      expect(File.exist?(File.join(@project_path, 'eslint.config.js'))).to be true
    end

    it 'generates tailwind config' do
      expect(File.exist?(File.join(@project_path, 'tailwind.config.js'))).to be true
    end

    it 'generates .node-version and .nvmrc' do
      expect(File.exist?(File.join(@project_path, '.node-version'))).to be true
      expect(File.exist?(File.join(@project_path, '.nvmrc'))).to be true
    end

    it 'generates docker-compose with vite service' do
      expect(File.read(File.join(@project_path, 'docker-compose.yml'))).to include('vite:')
    end

    it 'generates CI with frontend-tests job' do
      expect(File.read(File.join(@project_path, '.github/workflows/ci.yml'))).to include('frontend-tests')
    end

    it 'has node_modules installed' do
      expect(Dir.exist?(File.join(@project_path, 'node_modules'))).to be true
    end
  end

  # ── API Only + MySQL ─────────────────────────────────────────────────────

  describe 'API Only + MySQL' do
    before(:all) do
      skip 'Set RUN_INTEGRATION=1 to run' unless ENV['RUN_INTEGRATION']
      @project_path = self.class.generate_project('test_mysql', {
                                                    'TEMPLATE_APP_TYPE' => 'API Only',
                                                    'TEMPLATE_DB' => 'MySQL'
                                                  })
    end

    after(:all) { FileUtils.rm_rf(File.dirname(@project_path)) if @project_path }

    it 'generates Gemfile with mysql2 adapter' do
      gemfile = File.read(File.join(@project_path, 'Gemfile'))
      expect(gemfile).to include('gem "mysql2"')
      expect(gemfile).not_to include('gem "pg"')
    end

    it 'generates database.yml with mysql2 adapter' do
      expect(File.read(File.join(@project_path, 'config/database.yml'))).to include('adapter: mysql2')
    end

    it 'generates database.yml with ENV vars' do
      db_config = File.read(File.join(@project_path, 'config/database.yml'))
      expect(db_config).to include('DATABASE_HOST')
      expect(db_config).to include('DATABASE_USER')
    end

    it 'generates docker-compose with MySQL service' do
      compose = File.read(File.join(@project_path, 'docker-compose.yml'))
      expect(compose).to include('mysql:8.4')
      expect(compose).to include('3306:3306')
    end

    it 'generates docker-compose with root user for MySQL' do
      compose = File.read(File.join(@project_path, 'docker-compose.yml'))
      expect(compose).to include('DATABASE_USER: root')
      expect(compose).to include('DATABASE_PASSWORD: rootpassword')
    end

    it 'generates Dockerfile.dev with libmariadb-dev (not libmysqlclient-dev)' do
      dockerfile = File.read(File.join(@project_path, 'Dockerfile.dev'))
      expect(dockerfile).to include('libmariadb-dev')
      expect(dockerfile).not_to include('libmysqlclient-dev')
    end

    it 'generates CI workflow with MySQL service' do
      expect(File.read(File.join(@project_path, '.github/workflows/ci.yml'))).to include('mysql')
    end

    it 'generates .env.example with MySQL credentials' do
      expect(File.read(File.join(@project_path, '.env.example'))).to include('DATABASE_USER=root')
    end

    it 'generates Makefile with mysql db-console command' do
      expect(File.read(File.join(@project_path, 'Makefile'))).to include('mysql')
    end

    it 'generates HealthController and smoke tests' do
      expect(File.exist?(File.join(@project_path, 'app/controllers/health_controller.rb'))).to be true
      expect(File.exist?(File.join(@project_path, 'spec/smoke/rails_smoke_spec.rb'))).to be true
    end
  end

  # ── API Only + SQLite ────────────────────────────────────────────────────

  describe 'API Only + SQLite' do
    before(:all) do
      skip 'Set RUN_INTEGRATION=1 to run' unless ENV['RUN_INTEGRATION']
      @project_path = self.class.generate_project('test_sqlite', {
                                                    'TEMPLATE_APP_TYPE' => 'API Only',
                                                    'TEMPLATE_DB' => 'SQLite'
                                                  })
    end

    after(:all) { FileUtils.rm_rf(File.dirname(@project_path)) if @project_path }

    it 'generates Gemfile with sqlite3 adapter' do
      gemfile = File.read(File.join(@project_path, 'Gemfile'))
      expect(gemfile).to include('gem "sqlite3"')
      expect(gemfile).not_to include('gem "pg"')
    end

    it 'uses sqlite3 in database.yml' do
      expect(File.read(File.join(@project_path, 'config/database.yml'))).to include('sqlite3')
    end

    it 'generates docker-compose without db service' do
      compose = File.read(File.join(@project_path, 'docker-compose.yml'))
      expect(compose).not_to include('postgres')
      expect(compose).not_to include('mysql')
      expect(compose).to include('web:')
    end

    it 'generates docker-compose without db healthcheck dependency' do
      expect(File.read(File.join(@project_path, 'docker-compose.yml'))).not_to include('condition: service_healthy')
    end

    it 'does not generate db volume' do
      compose = File.read(File.join(@project_path, 'docker-compose.yml'))
      expect(compose).not_to include('postgresql_data')
      expect(compose).not_to include('mysql_data')
    end

    it 'generates CI workflow with sqlite3' do
      expect(File.read(File.join(@project_path, '.github/workflows/ci.yml'))).to include('sqlite3')
    end

    it 'generates HealthController and smoke tests' do
      expect(File.exist?(File.join(@project_path, 'app/controllers/health_controller.rb'))).to be true
      expect(File.exist?(File.join(@project_path, 'spec/smoke/rails_smoke_spec.rb'))).to be true
    end

    it 'generates DEVELOPMENT.md' do
      expect(File.read(File.join(@project_path, 'DEVELOPMENT.md'))).to include('SQLite')
    end
  end

  # ── Monolith + PostgreSQL ────────────────────────────────────────────────

  describe 'Monolith + PostgreSQL' do
    before(:all) do
      skip 'Set RUN_INTEGRATION=1 to run' unless ENV['RUN_INTEGRATION']
      @project_path = self.class.generate_project('test_mono', {
                                                    'TEMPLATE_APP_TYPE' => 'Monolith (Rails-native frontend)',
                                                    'TEMPLATE_DB' => 'PostgreSQL'
                                                  })
    end

    after(:all) { FileUtils.rm_rf(File.dirname(@project_path)) if @project_path }

    it 'generates Gemfile with Hotwire gems' do
      gemfile = File.read(File.join(@project_path, 'Gemfile'))
      expect(gemfile).to include('gem "turbo-rails"')
      expect(gemfile).to include('gem "stimulus-rails"')
      expect(gemfile).to include('gem "tailwindcss-rails"')
    end

    it 'generates Gemfile with jbuilder' do
      expect(File.read(File.join(@project_path, 'Gemfile'))).to include('gem "jbuilder"')
    end

    it 'generates Gemfile without rack-cors' do
      expect(File.read(File.join(@project_path, 'Gemfile'))).not_to include('gem "rack-cors"')
    end

    it 'does not generate CORS initializer' do
      expect(File.exist?(File.join(@project_path, 'config/initializers/cors.rb'))).to be false
    end

    it 'generates docker-compose with tailwind service' do
      compose = File.read(File.join(@project_path, 'docker-compose.yml'))
      expect(compose).to include('tailwind:')
      expect(compose).to include('tailwindcss:watch')
    end

    it 'generates docker-compose without vite service' do
      expect(File.read(File.join(@project_path, 'docker-compose.yml'))).not_to include('vite:')
    end

    it 'generates tailwind.config.js for ERB views' do
      expect(File.read(File.join(@project_path, 'tailwind.config.js'))).to include('app/views/**/*.html.erb')
    end

    it 'does not generate React/Vite files' do
      expect(File.exist?(File.join(@project_path, 'vite.config.ts'))).to be false
      expect(File.exist?(File.join(@project_path, 'tsconfig.json'))).to be false
    end

    it 'generates ApplicationController with Base (not API)' do
      controller = File.read(File.join(@project_path, 'app/controllers/application_controller.rb'))
      expect(controller).to include('ActionController::Base')
    end
  end
end
