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

  RECOVERY_CODE_COUNT = 10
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
    ActiveRecord::Encryption.config.primary_key.present?
  rescue ActiveRecord::Encryption::Errors::Configuration
    false
  end

  def otp
    ROTP::TOTP.new(otp_secret, issuer: otp_issuer)
  end

  # otpauth:// URI for the QR code / manual entry during enrollment.
  def otp_provisioning_uri
    otp.provisioning_uri(email_address)
  end

  # Fresh secret for a (re-)enrollment; clears any earlier two-factor state.
  def start_otp_enrollment!
    update!(otp_secret: ROTP::Base32.random, otp_enabled: false, otp_recovery_codes: [], otp_last_used_at: nil)
  end

  # True for a current code that hasn't been used yet. A code works once: its
  # timestep is claimed with a conditional UPDATE, so two requests carrying
  # the same code can't both succeed.
  def verify_otp(code)
    return false if otp_secret.blank? || !code.is_a?(String) || code.blank?

    timestep = otp.verify(code.delete(" ").strip, drift_behind: OTP_DRIFT, drift_ahead: OTP_DRIFT,
                          after: otp_last_used_at)
    return false unless timestep

    claimed = User.where(id: id)
                  .where("otp_last_used_at IS NULL OR otp_last_used_at < ?", timestep)
                  .update_all(otp_last_used_at: timestep)
    return false if claimed.zero?

    # Already written by the UPDATE above: mirror it without leaving a pending
    # change (a later with_lock on this object would refuse one).
    self.otp_last_used_at = timestep
    clear_attribute_changes([ :otp_last_used_at ])
    true
  end

  def enable_otp!
    update!(otp_enabled: true)
  end

  def disable_otp!
    update!(otp_enabled: false, otp_secret: nil, otp_recovery_codes: [], otp_last_used_at: nil)
  end

  # Make and store fresh recovery codes, returning the plain text to show once.
  def generate_recovery_codes!
    plain = Array.new(RECOVERY_CODE_COUNT) { SecureRandom.alphanumeric(10).downcase }
    # Same bcrypt cost as has_secure_password (the minimum in tests).
    cost = ActiveModel::SecurePassword.min_cost ? BCrypt::Engine::MIN_COST : BCrypt::Engine.cost
    update!(otp_recovery_codes: plain.map { |c| BCrypt::Password.create(c, cost: cost).to_s })
    plain
  end

  # Match a recovery code and use it up. Under a row lock, so the same code
  # can't be used by two requests at once.
  def verify_and_consume_recovery_code!(code)
    return false unless code.is_a?(String)

    code = code.strip.downcase.delete(" -")
    return false if code.blank?

    with_lock do
      idx = otp_recovery_codes.index { |hash| BCrypt::Password.new(hash) == code rescue false }
      next false unless idx

      update!(otp_recovery_codes: otp_recovery_codes.reject.with_index { |_, i| i == idx })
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
    token.is_a?(String) && token.present? && otp_challenge_digest.present? &&
      otp_challenge_started_at.present? && otp_challenge_started_at > CHALLENGE_TTL.ago &&
      otp_challenge_failures < MAX_CHALLENGE_FAILURES &&
      ActiveSupport::SecurityUtils.secure_compare(otp_challenge_digest, Digest::SHA256.hexdigest(token))
  end

  # Counts a wrong code (atomically); returns true when the challenge is spent.
  def record_otp_challenge_failure!
    User.where(id: id).update_all("otp_challenge_failures = otp_challenge_failures + 1")
    reload.otp_challenge_failures >= MAX_CHALLENGE_FAILURES
  end

  def clear_otp_challenge!
    update_columns(otp_challenge_digest: nil, otp_challenge_started_at: nil, otp_challenge_failures: 0)
  end

  private

  # The name authenticator apps show next to the code.
  def otp_issuer
    Setting.instance.site_name.presence || "EDO CMS"
  end
end
