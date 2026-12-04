class User < ApplicationRecord
  PASSWORD_MIN_LENGTH = 12

  has_secure_password
  has_many :sessions, dependent: :destroy

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  # ── Two-factor sign-in (optional, per account) ──
  #
  # A TOTP code from an authenticator app, or a one-time recovery code, after
  # the password. Each admin turns it on from Admin → Two-factor. The secret is
  # encrypted at rest (Active Record encryption keys in the credentials: see
  # User.two_factor_available?); recovery codes are stored as bcrypt hashes.
  encrypts :otp_secret

  RECOVERY_CODE_COUNT  = 10
  RECOVERY_CODE_LENGTH = 10
  # Clock-skew tolerance, in seconds (ROTP's unit): the previous and next
  # 30-second code are accepted too.
  OTP_DRIFT = 30
  # The login's second step: a pending challenge lasts this long and allows
  # this many wrong codes. Kept on the server, so an old cookie can't reset it.
  CHALLENGE_TTL          = 5.minutes
  MAX_CHALLENGE_FAILURES = 5

  # Two-factor needs Active Record encryption keys (for otp_secret). A fork
  # that hasn't added them yet gets a message on the setup page instead of
  # an exception.
  def self.two_factor_available?
    config = ActiveRecord::Encryption.config
    config.primary_key.present? && config.deterministic_key.present? && config.key_derivation_salt.present?
  rescue ActiveRecord::Encryption::Errors::Configuration
    false
  end

  def otp(secret = otp_secret)
    ROTP::TOTP.new(secret, issuer: otp_issuer)
  end

  # otpauth:// URI for the QR code / manual entry during enrollment. The
  # pending secret lives in the browser's (encrypted) Rails session until it's
  # confirmed: nothing is written to the account by just opening the page, so
  # a stolen session can't plant a secret the owner would later confirm.
  def otp_provisioning_uri(secret)
    otp(secret).provisioning_uri(email_address)
  end

  # Turn two-factor on with a confirmed pending secret. Returns the plain
  # recovery codes to show once, or nil when the code doesn't match or it's
  # already on. The slow hashing happens first; then, in one transaction
  # under a row lock, the update and the caller's block (the new session),
  # so two submits can't both turn it on, and it's never on without codes.
  def enable_otp!(secret, code)
    return nil unless secret.is_a?(String) && secret.present? && code.is_a?(String) && code.present?

    timestep = otp(secret).verify(code.delete(" ").strip, drift_behind: OTP_DRIFT, drift_ahead: OTP_DRIFT)
    return nil unless timestep

    plain = new_recovery_codes
    hashes = hash_recovery_codes(plain)
    transaction do
      lock!
      return nil if otp_enabled?

      update!(otp_secret: secret, otp_enabled: true, otp_last_used_at: timestep, otp_recovery_codes: hashes)
      yield if block_given?
    end
    plain
  end

  # True for a current code that hasn't been used yet. A code works once: its
  # timestep is claimed with a conditional UPDATE, so two requests carrying
  # the same code can't both succeed.
  def verify_otp(code)
    return false if !otp_enabled? || otp_secret.blank? || !code.is_a?(String) || code.blank?

    timestep = otp.verify(code.delete(" ").strip, drift_behind: OTP_DRIFT, drift_ahead: OTP_DRIFT,
                          after: otp_last_used_at)
    return false unless timestep

    claimed = User.where(id: id, otp_enabled: true)
                  .where("otp_last_used_at IS NULL OR otp_last_used_at < ?", timestep)
                  .update_all(otp_last_used_at: timestep)
    return false if claimed.zero?

    # Already written by the UPDATE above: mirror it without leaving a pending
    # change (a later with_lock on this object would refuse one).
    self.otp_last_used_at = timestep
    clear_attribute_changes([ :otp_last_used_at ])
    true
  end

  # Written column by column: no validation and, above all, no read of the
  # encrypted secret, so it works even when the encryption keys are gone
  # (the lockout rake task). Also closes any login waiting on a code.
  def disable_otp!
    update_columns(otp_enabled: false, otp_secret: nil, otp_recovery_codes: [], otp_last_used_at: nil,
                   otp_challenge_digest: nil, otp_challenge_started_at: nil, otp_challenge_failures: 0)
  end

  # Replace the recovery codes, returning the plain text to show once, or nil
  # when two-factor was turned off meanwhile (the hashing is slow; the write
  # is conditional, so codes never land on a disabled account).
  def generate_recovery_codes!
    plain = new_recovery_codes
    hashes = hash_recovery_codes(plain)
    return nil unless User.where(id: id, otp_enabled: true).update_all(otp_recovery_codes: hashes, updated_at: Time.current) == 1

    self.otp_recovery_codes = hashes
    clear_attribute_changes([ :otp_recovery_codes ])
    plain
  end

  # Match a recovery code and use it up. The bcrypt comparisons run before
  # the row lock (they're slow); the lock only confirms the code is still
  # there and removes it, so the same code can't work for two requests.
  def verify_and_consume_recovery_code!(code)
    return false unless otp_enabled? && code.is_a?(String)

    code = code.strip.downcase.delete(" -")
    return false unless code.match?(/\A[a-z0-9]{#{RECOVERY_CODE_LENGTH}}\z/) # a 6-digit app code never is

    match = otp_recovery_codes.find { |hash| BCrypt::Password.new(hash) == code rescue false }
    return false unless match

    with_lock do # reloads the row
      next false unless otp_enabled? && otp_recovery_codes.include?(match)

      update!(otp_recovery_codes: otp_recovery_codes - [ match ])
      true
    end
  end

  # Either kind of code: a current TOTP code or an unused recovery code.
  def verify_second_factor(code)
    verify_otp(code) || verify_and_consume_recovery_code!(code)
  end

  # ── The login's second step ──

  # Called after a correct password. Returns the token the browser keeps in
  # its session; only its digest is stored. A new challenge replaces any
  # earlier one.
  def start_otp_challenge!
    token = SecureRandom.urlsafe_base64(32)
    update_columns(otp_challenge_digest: Digest::SHA256.hexdigest(token),
                   otp_challenge_started_at: Time.current, otp_challenge_failures: 0)
    token
  end

  def otp_challenge_open?(token)
    otp_enabled? && token.is_a?(String) && token.present? && otp_challenge_digest.present? &&
      otp_challenge_started_at.present? && otp_challenge_started_at > CHALLENGE_TTL.ago &&
      otp_challenge_failures < MAX_CHALLENGE_FAILURES &&
      ActiveSupport::SecurityUtils.secure_compare(otp_challenge_digest, Digest::SHA256.hexdigest(token))
  end

  # Takes one of the challenge's attempts before the code is checked, in a
  # single conditional UPDATE: parallel requests can't get more than
  # MAX_CHALLENGE_FAILURES tries between them, and a request from an older
  # login can't spend a newer one's attempts. False when none is left.
  def claim_otp_challenge_attempt!(token)
    return false unless otp_enabled? && token.is_a?(String) && token.present?

    User.where(id: id, otp_enabled: true, otp_challenge_digest: Digest::SHA256.hexdigest(token))
        .where("otp_challenge_started_at > ?", CHALLENGE_TTL.ago)
        .where("otp_challenge_failures < ?", MAX_CHALLENGE_FAILURES)
        .update_all("otp_challenge_failures = otp_challenge_failures + 1") == 1
  end

  # Close this login's challenge, only while two-factor is on: true when this
  # call closed it. A login finishes only if it does (under the row lock, see
  # TwoFactorChallengesController#create), so a challenge that a password
  # reset or a parallel request closed in the meantime can't open a session.
  def consume_otp_challenge!(token)
    return false unless token.is_a?(String) && token.present?

    User.where(id: id, otp_enabled: true, otp_challenge_digest: Digest::SHA256.hexdigest(token))
        .update_all(otp_challenge_digest: nil, otp_challenge_started_at: nil, otp_challenge_failures: 0) == 1
  end

  # Close whichever challenge is open (a password reset).
  def clear_otp_challenge!
    update_columns(otp_challenge_digest: nil, otp_challenge_started_at: nil, otp_challenge_failures: 0)
  end

  private

  def new_recovery_codes
    Array.new(RECOVERY_CODE_COUNT) { SecureRandom.alphanumeric(RECOVERY_CODE_LENGTH).downcase }
  end

  # Same bcrypt cost as has_secure_password (the minimum in tests).
  def hash_recovery_codes(plain)
    cost = ActiveModel::SecurePassword.min_cost ? BCrypt::Engine::MIN_COST : BCrypt::Engine.cost
    plain.map { |c| BCrypt::Password.create(c, cost: cost).to_s }
  end

  # The name authenticator apps show next to the code.
  def otp_issuer
    Setting.instance.site_name.presence || "EDO CMS"
  end
end
