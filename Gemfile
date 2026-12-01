source 'https://rubygems.org'

ruby file: '.ruby-version'

gem 'bcrypt', '~> 3.1'
gem 'bootsnap', require: false
gem 'omniauth', '~> 2.4'
gem 'omniauth_openid_connect', '~> 0.8'
gem 'omniauth-rails_csrf_protection', '~> 2.0'
gem 'pg', '~> 1.7'
gem 'propshaft'
gem 'puma', '>= 8.0'
gem 'rails', '~> 8.1.4', '>= 8.1.4.1'
gem 'tzinfo-data', platforms: %i[windows jruby]

group :development, :test do
  gem 'brakeman', require: false
  gem 'bundler-audit', require: false
  gem 'debug', platforms: %i[mri windows], require: 'debug/prelude'
  gem 'dotenv-rails'
  gem 'rubocop', require: false
  gem 'rubocop-minitest', require: false
  gem 'rubocop-rails', require: false
end

group :test do
  gem 'simplecov', require: false
  gem 'webmock', require: false
end
