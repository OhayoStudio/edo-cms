namespace :users do
  # For an admin who lost both their phone and their recovery codes:
  #   bin/rails users:disable_two_factor EMAIL=someone@example.com
  # (with Kamal: bin/kamal app exec "bin/rails users:disable_two_factor EMAIL=…")
  # Signs the account out everywhere; the next sign-in needs only the password,
  # and two-factor can be set up again from Admin → Two-factor.
  desc "Turn off two-factor sign-in for the user with EMAIL"
  task disable_two_factor: :environment do
    email = ENV["EMAIL"].to_s.strip.downcase
    abort "Usage: bin/rails users:disable_two_factor EMAIL=someone@example.com" if email.empty?

    user = User.find_by(email_address: email) or abort "No user with the email address #{email}."
    user.with_lock do # a login finishing its second step can't fall in between
      user.disable_otp! # doesn't need the encryption keys
      user.sessions.destroy_all
    end
    puts "Two-factor sign-in is off for #{email}, and its sessions are signed out."
  end
end
