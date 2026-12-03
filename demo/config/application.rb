# frozen_string_literal: true

require_relative "boot"

require "rails"
require "active_record/railtie"
require "active_job/railtie"
require "action_controller/railtie"

Bundler.require(*Rails.groups)

module Demo
  class Application < Rails::Application
    config.load_defaults 8.1
    config.api_only = false
    config.eager_load = false
    config.time_zone = "UTC"
    config.secret_key_base = "demo-only-not-secret"
    config.hosts.clear
    config.autoload_lib(ignore: %w[tasks])
  end
end
