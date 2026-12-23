# frozen_string_literal: true

require "defra_ruby/padlock"

DefraRuby::Padlock.configure do |config|
  config.padlock_api_username = ENV.fetch("WCRS_PADLOCK_USERNAME", nil)
  config.padlock_api_password = ENV.fetch("WCRS_PADLOCK_PASSWORD", nil)
  config.lock_interface = ENV.fetch("WCRS_PADLOCK_LOCK_INTERFACE", nil)
end
