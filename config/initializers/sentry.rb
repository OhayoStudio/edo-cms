Sentry.init do |config|
  config.dsn = ENV["SENTRY_DSN"]
  config.breadcrumbs_logger = [ :active_support_logger, :http_logger ]
  config.traces_sample_rate = 1.0
  config.enabled_environments = %w[production]
  # Errors a job catches to carry on (Rails.error.report) reach Sentry too, not only the log.
  config.rails.register_error_subscriber = true
  # sentry-rails 7 ships Rails logs to Sentry Logs by default; keep them local.
  config.rails.structured_logging.enabled = false
end
