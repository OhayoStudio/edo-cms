class ApplicationMailer < ActionMailer::Base
  # A real sender: mail providers refuse example.com, and a password reset that never
  # arrives is a lockout. MAILER_FROM wins, else the contact email from Settings.
  default from: -> { ENV["MAILER_FROM"].presence || Setting.instance.contact_email.presence || "from@example.com" }
  layout "mailer"
end
