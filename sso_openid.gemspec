$:.push File.expand_path("../lib", __FILE__)

# Maintain your gem's version:
require "sso_openid/version"

# Describe your gem and declare its dependencies:
Gem::Specification.new do |s|
  s.name        = "sso_openid"
  s.version     = SsoOpenid::VERSION
  s.authors     = ["Timothy King"]
  s.email       = ["timothy.king@networkforgood.com"]
  s.homepage    = "http://github.com/NetworkForGood"
  s.summary = "OpenID implimentation for NFG Rails apps"
  s.license     = "MIT"

  s.files = Dir["{app,config,db,lib}/**/*", "MIT-LICENSE", "Rakefile", "README.rdoc"]
  s.test_files = Dir["test/**/*"]

  # Depend only on the Rails components the engine uses (not the whole `rails` gem), so we do
  # not pull in activestorage, actionmailer (net-imap), actioncable, etc.
  s.add_dependency "railties", "~> 7.2"
  s.add_dependency "actionpack", "~> 7.2"
  s.add_dependency "actionview", "~> 7.2"
  s.add_dependency "activesupport", "~> 7.2"
  s.add_dependency "omniauth", "~> 2.1"
  s.add_dependency "omniauth-rails_csrf_protection", "~> 2.0"
  s.add_dependency "omniauth_openid_connect", "~> 0.6.1"
  s.add_dependency "json-jwt"
  s.add_dependency "nokogiri", ">= 1.19.5"
  s.add_dependency "logger"
  s.add_dependency "bigdecimal"
  s.add_dependency "drb"

  s.add_development_dependency "activerecord", "~> 7.2"
  s.add_development_dependency "sqlite3", ">= 2.10.2"
  s.add_development_dependency "rspec-rails", "~> 6.1"
  s.add_development_dependency "rspec_junit_formatter"
  s.add_development_dependency "database_cleaner"
  s.add_development_dependency "capybara"
  s.add_development_dependency "pry"
  s.add_development_dependency "pry-byebug"
  s.add_development_dependency "webmock"
end
