# Optional two-factor sign-in (TOTP + one-time recovery codes).
#
# users: the encrypted TOTP secret, whether it's on, the bcrypt-hashed
# recovery codes, the timestep of the last accepted code (a code works once),
# and the pending second step of a login (a digest of the token the browser
# holds, when it began, wrong codes so far). Kept on the server so an old
# cookie can't replay or reset it.
# sessions: when the session passed the second factor.
class AddTwoFactorToUsers < ActiveRecord::Migration[8.1]
  def change
    change_table :users, bulk: true do |t|
      t.string   :otp_secret
      t.boolean  :otp_enabled, null: false, default: false
      t.jsonb    :otp_recovery_codes, null: false, default: []
      t.bigint   :otp_last_used_at
      t.string   :otp_challenge_digest
      t.datetime :otp_challenge_started_at
      t.integer  :otp_challenge_failures, null: false, default: 0
    end
    add_column :sessions, :two_factor_verified_at, :datetime
  end
end
