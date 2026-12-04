# Pin npm packages by running ./bin/importmap

pin "application"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers"

# The rich-text editor (~330 KB gzipped) is only needed in the admin: public
# pages render the saved HTML. These are preloaded for the "admin" entry point only.
pin "admin", preload: "admin"
pin "lexxy", to: "lexxy.js", preload: "admin"
pin "@rails/activestorage", to: "activestorage.esm.js", preload: "admin" # to support attachments
