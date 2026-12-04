class Session < ApplicationRecord
  belongs_to :user

  before_create { self.last_active_at ||= Time.current }

  # A session expires after IDLE_TIMEOUT without activity (sliding), or once it
  # reaches ABSOLUTE_TIMEOUT regardless of activity (caps a stolen cookie's life).
  # Sessions only open the admin, so they're short: a day idle, a week at most.
  IDLE_TIMEOUT     = 24.hours
  ABSOLUTE_TIMEOUT = 7.days
  # Don't write last_active_at on every request — only once activity is this stale.
  ACTIVITY_WRITE_THROTTLE = 1.hour

  def expired?
    last_active_at < IDLE_TIMEOUT.ago || created_at < ABSOLUTE_TIMEOUT.ago
  end

  # A session opens the admin while it hasn't expired and, for an account with
  # two-factor on, passed the second factor. Turning two-factor on ends the
  # account's other sessions; this is the backstop for any made without it.
  def usable?
    !expired? && (two_factor_verified_at.present? || !user.otp_enabled?)
  end

  # Refresh the sliding idle window, throttled to avoid a DB write per request.
  def touch_last_active!
    return if last_active_at > ACTIVITY_WRITE_THROTTLE.ago

    update_column(:last_active_at, Time.current)
  end
end
