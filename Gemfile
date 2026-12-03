# frozen_string_literal: true

source "https://rubygems.org"
gemspec

# CI pins these to test the lowest and highest supported versions, e.g.
# RAILS_VERSION="~> 7.2.0" RES_VERSION="~> 3.1.0".
# Empty values (as CI sets for unpinned jobs) mean "latest".
rails_version = ENV["RAILS_VERSION"].to_s.strip
res_version = ENV["RES_VERSION"].to_s.strip

gem "activerecord", rails_version unless rails_version.empty?
unless res_version.empty?
  gem "ruby_event_store", res_version
  gem "ruby_event_store-browser", res_version
end

group :development, :test do
  gem "minitest", "~> 5.25"
  gem "rack", "~> 3.0"
  gem "rake", ">= 13.0"
  gem "ruby_event_store-active_record", res_version.empty? ? ">= 3.1" : res_version
  gem "sqlite3", ">= 2.0"
end

# Only needed to run the tests against PostgreSQL or MySQL (DATABASE_URL).
group :postgres, optional: true do
  gem "pg", ">= 1.5"
end

group :mysql, optional: true do
  gem "mysql2", ">= 0.5"
end
