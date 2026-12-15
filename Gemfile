# frozen_string_literal: true

source "https://rubygems.org"

ruby "4.0.10"

# Use Dart Sass with the Sprockets asset pipeline
gem "dartsass-sprockets"

# Declare your gem's dependencies in waste_carriers_engine.gemspec.
# Bundler will treat runtime dependencies like base dependencies, and
# development dependencies will be added by default to the :development group.
gemspec

# GOV.UK styling
gem "defra_ruby_template", "~> 6.4"

gem "mongo_session_store"

gem "defra_ruby_padlock",
    git: "https://github.com/DEFRA/defra-ruby-padlock",
    branch: "main"

gem "matrix", "~> 0.4.2"

gem "secure_headers", "~> 7.3.0"

# Turbolinks makes following links in your web application faster. Read more: https://github.com/rails/turbolinks
gem "turbolinks", "~> 5.2.1"

group :development, :test do
  # Call "debugger" anywhere in the code to stop execution and get a debugger console
  gem "debug"

  # Apply our style guide to ensure consistency in how the code is written
  gem "defra_ruby_style", "~> 0.3.0"

  gem "dotenv-rails", "~> 2.8.1"

  gem "rspec-rails", "~> 8.0"

  gem "rubocop", require: false
  gem "rubocop-factory_bot", require: false
  gem "rubocop-rspec", require: false
  gem "rubocop-rspec_rails", require: false

end

# Remainder of Gemfile.lock omitted for brevity

group :development do
  # Access an IRB console on exception pages or by using <%= console %> in views
  gem "web-console", "~> 4.2.0"

  # Spring speeds up development by keeping your application running in the background. Read more: https://github.com/rails/spring
  gem "spring", "~> 4.1.1"

  gem "spring-commands-rspec", "~> 1.0.4"

  gem "stateoscope", "~> 0.1.3", group: :development

end

group :test do

  gem "database_cleaner-mongoid", "~> 2.0.1"

  gem "factory_bot_rails", "~> 6.2.0", require: false

  gem "faker", "~> 3.2.0"

  gem "govuk_design_system_formbuilder", "~> 6.4"

  gem "observer", "~> 0.1.2"

  gem "rails-controller-testing", "~> 1.0.5"

  gem "rspec-html-matchers", "~> 0.10.0"

  gem "simplecov", "~> 0.22.0", require: false

  gem "timecop", "~> 0.9.6"

  gem "vcr", "~> 6.2.0"

  gem "webmock", "~> 3.18.1"

end
