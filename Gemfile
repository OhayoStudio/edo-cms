source "https://rubygems.org"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.1.4"
gem "dotenv-rails", groups: %i[development test]
gem "meta-tags", "~> 2.25"
gem "google-cloud-storage", require: false
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# Use postgresql as the database for Active Record
gem "pg", "~> 1.7"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"
# Use JavaScript with ESM import maps [https://github.com/rails/importmap-rails]
# Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
gem "turbo-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"
# Use Tailwind CSS [https://github.com/rails/tailwindcss-rails]
gem "tailwindcss-rails"
# Build JSON APIs with ease [https://github.com/rails/jbuilder]
gem "jbuilder"

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
gem "bcrypt", "~> 3.1.7"

# Optional two-factor sign-in for the admin: TOTP codes and the enrollment QR code
gem "rotp", "~> 6.3"
gem "rqrcode", "~> 2.2"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Use the database-backed adapters for Rails.cache, Active Job, and Action Cable
gem "solid_cache"
gem "solid_queue"
gem "solid_cable"

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Deploy this application anywhere as a Docker container [https://kamal-deploy.org]
gem "kamal", require: false

# Add HTTP asset caching/compression and X-Sendfile acceleration to Puma [https://github.com/basecamp/thruster/]
gem "thruster", require: false

# Use Active Storage variants [https://guides.rubyonrails.org/active_storage_overview.html#transforming-images]
gem "image_processing", "~> 2.2"
gem "mini_magick"

# Added by Jerome:
gem "friendly_id"
gem "httparty"
gem "kaminari"
gem "view_component"
gem "lexxy", "~> 1.0.4"
gem "sentry-ruby"
gem "sentry-rails"

# i18n: ships date/number/pluralization formats for every locale rails-i18n
# supports (we use Japanese era markers, JP date formats, etc.).
gem "rails-i18n", "~> 8.1"

# Markdown for static pages served by PagesController (terms, privacy,
# and any per-site additions). Pure Ruby — no system deps.
gem "kramdown", "~> 2.6"

# Leaving default gems in Ruby 3.5 — declared so mini_magick (and others
# that `require "benchmark"`) don't emit deprecation warnings on 3.4.
gem "benchmark"

group :development, :test do
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false

  # Find missing/unused translation keys (bin/i18n-tasks missing | unused).
  gem "i18n-tasks", "~> 1.2", require: false
end

group :development do
  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"
end

group :test do
  # Use system testing [https://guides.rubyonrails.org/testing.html#system-testing]
  gem "capybara"
  gem "selenium-webdriver"
  gem "rails-controller-testing"
end

gem "importmap-rails", "~> 2.2"
