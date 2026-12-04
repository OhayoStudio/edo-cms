require "test_helper"

class UserTwoFactorTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @user.update!(otp_secret: ROTP::Base32.random, otp_enabled: true)
  end

  def code_at(time) = @user.otp.at(time)

  test "the secret is encrypted at rest" do
    raw = User.connection.select_value("SELECT otp_secret FROM users WHERE id = #{@user.id}")
    assert_not_equal @user.otp_secret, raw
    assert_equal @user.otp_secret, @user.reload.otp_secret
  end

  test "the authenticator app shows the site name" do
    Setting.instance.update!(site_name: "Example Journal")
    assert_includes @user.otp_provisioning_uri(ROTP::Base32.random), "issuer=Example%20Journal"
  end

  test "a current code works, and only once" do
    code = @user.otp.now
    assert @user.verify_otp(code)
    assert_not @user.reload.verify_otp(code), "a code must not work twice"
  end

  test "codes from just before and after are accepted, older ones are not" do
    travel_to Time.zone.local(2026, 12, 4, 12, 0, 15) # mid-timestep: no boundary during the test
    assert @user.verify_otp(code_at(Time.current - 30))
    @user.update_column(:otp_last_used_at, nil)
    assert @user.reload.verify_otp(code_at(Time.current + 30))
    @user.update_column(:otp_last_used_at, nil)
    assert_not @user.reload.verify_otp(code_at(Time.current - 120))
  end

  test "blank, non-string and wrong codes fail" do
    [ nil, "", "000000", [ "123456" ], { "a" => "b" } ].each { |c| assert_not @user.verify_second_factor(c), c.inspect }
    [ nil, "", "000000", [ "123456" ], { "a" => "b" } ].each { |c| assert_not @user.verify_otp(c), c.inspect }
  end

  test "a recovery code works once, ignoring case, spaces and dashes" do
    codes = @user.generate_recovery_codes!
    assert_equal User::RECOVERY_CODE_COUNT, codes.size
    assert_not_includes @user.reload.otp_recovery_codes, codes.first, "only hashes are stored"

    spaced = codes.first.upcase.scan(/.{1,5}/).join("-")
    assert @user.verify_and_consume_recovery_code!(spaced)
    assert_not @user.verify_and_consume_recovery_code!(codes.first)
    assert_equal User::RECOVERY_CODE_COUNT - 1, @user.reload.otp_recovery_codes.size
  end

  test "verify_second_factor takes either kind of code" do
    codes = @user.generate_recovery_codes!
    assert @user.verify_second_factor(@user.otp.now)
    assert @user.verify_second_factor(codes.last)
    assert_not @user.verify_second_factor("nope")
  end

  test "a challenge is open for its token only, until it expires or fails too often" do
    token = @user.start_otp_challenge!
    assert @user.reload.otp_challenge_open?(token)
    assert_not @user.otp_challenge_open?("other")
    assert_not @user.otp_challenge_open?(nil)

    newer = @user.start_otp_challenge!
    assert_not @user.reload.otp_challenge_open?(token), "a new login replaces the old challenge"

    travel User::CHALLENGE_TTL + 1.second do
      assert_not @user.reload.otp_challenge_open?(newer)
    end

    token = @user.start_otp_challenge!
    User::MAX_CHALLENGE_FAILURES.times { assert @user.claim_otp_challenge_attempt!(token) }
    assert_not @user.claim_otp_challenge_attempt!(token), "no attempt left"
    assert_not @user.reload.otp_challenge_open?(token)
  end

  test "an older login can't spend or close a newer one's challenge" do
    old = @user.start_otp_challenge!
    current = @user.start_otp_challenge!
    assert_not @user.claim_otp_challenge_attempt!(old)
    @user.consume_otp_challenge!(old)
    assert @user.reload.otp_challenge_open?(current)
  end

  test "no challenge is open once two-factor is off" do
    token = @user.start_otp_challenge!
    @user.disable_otp!
    assert_not @user.reload.otp_challenge_open?(token)
    assert_not @user.claim_otp_challenge_attempt!(token)
  end

  test "enable_otp! needs a code from the pending secret and stores the codes in the same step" do
    @user.disable_otp!
    secret = ROTP::Base32.random
    assert_nil @user.enable_otp!(secret, "000000")
    assert_nil @user.enable_otp!(secret, ROTP::TOTP.new(ROTP::Base32.random).now), "a code from another secret"
    assert_not @user.reload.otp_enabled?

    code = ROTP::TOTP.new(secret).now
    codes = @user.enable_otp!(secret, code)
    assert_equal User::RECOVERY_CODE_COUNT, codes.size
    @user.reload
    assert @user.otp_enabled?
    assert_equal secret, @user.otp_secret
    assert_equal User::RECOVERY_CODE_COUNT, @user.otp_recovery_codes.size
    assert_not @user.verify_otp(code), "the confirming code can't be used again"
  end

  test "turning it off clears the secret and the codes, without reading the secret" do
    @user.generate_recovery_codes!
    token = @user.start_otp_challenge!
    @user.claim_otp_challenge_attempt!(token)
    User.connection.execute("UPDATE users SET otp_secret = 'not decryptable' WHERE id = #{@user.id}") # e.g. the keys were lost
    fresh = User.find(@user.id) # holds the undecryptable ciphertext, as after lost keys
    fresh.disable_otp!
    @user.reload
    assert_not @user.otp_enabled?
    assert_nil @user.otp_secret
    assert_empty @user.otp_recovery_codes
    @user.reload
    assert_nil @user.otp_challenge_digest
    assert_nil @user.otp_challenge_started_at
    assert_equal 0, @user.otp_challenge_failures
  end

  test "a session made without the second factor stops working once it's on" do
    @user.disable_otp!
    plain = @user.sessions.create!
    verified = @user.sessions.create!(two_factor_verified_at: Time.current)
    assert plain.usable?

    @user.update!(otp_enabled: true)
    assert_not plain.reload.usable?
    assert verified.reload.usable?
  end
  test "with two-factor off, nothing about it works, even with leftover columns" do
    codes = @user.generate_recovery_codes!
    token = @user.start_otp_challenge!
    code = @user.otp.now
    # Loaded while it was on: these copies only pass the in-memory checks, so
    # it's the database-side ones (turned off meanwhile) that must refuse.
    stale = -> { User.find(@user.id) }
    copies = Array.new(4) { stale.call }
    User.where(id: @user.id).update_all(otp_enabled: false) # off, columns left behind
    before = User.find(@user.id).attributes.slice("otp_last_used_at", "otp_recovery_codes", "otp_challenge_failures", "otp_challenge_digest")

    assert_not copies[0].verify_otp(code)
    assert_not copies[1].verify_and_consume_recovery_code!(codes.first)
    assert_not copies[2].claim_otp_challenge_attempt!(token)
    assert_not copies[3].consume_otp_challenge!(token)
    assert_nil copies[0].generate_recovery_codes!
    assert_equal before, User.find(@user.id).attributes.slice(*before.keys), "nothing written"
    assert_not @user.reload.otp_challenge_open?(token)
  end

  test "recovery codes: anything not shaped like one is refused without a lookup" do
    @user.generate_recovery_codes!
    calls = 0
    original = BCrypt::Password.method(:new)
    BCrypt::Password.define_singleton_method(:new) { |*args| calls += 1; original.call(*args) }
    [ nil, "", "123456", "short", "x" * 11, "abc!defghi", [ "a" ], { "a" => 1 } ].each do |c|
      assert_not @user.verify_and_consume_recovery_code!(c), c.inspect
    end
    assert_equal 0, calls, "no bcrypt comparison for input that can't be a recovery code"
  ensure
    BCrypt::Password.singleton_class.send(:remove_method, :new)
  end

  test "a login finishes only if its challenge is still there to close" do
    token = @user.start_otp_challenge!
    assert @user.claim_otp_challenge_attempt!(token)
    @user.clear_otp_challenge! # e.g. a password reset while the code was being checked
    assert_not @user.consume_otp_challenge!(token)

    token = @user.start_otp_challenge!
    assert @user.consume_otp_challenge!(token)
    assert_not @user.consume_otp_challenge!(token), "a second request with another valid code"
    assert_not @user.consume_otp_challenge!(""), "a blank token closes nothing"
  end

  test "enable_otp! refuses a blank secret and a second turn-on" do
    @user.disable_otp!
    assert_nil @user.enable_otp!("", "123456")
    assert_not @user.reload.otp_enabled?

    secret = ROTP::Base32.random
    stale = User.find(@user.id) # loaded while it was off, like a second submit
    assert @user.enable_otp!(secret, ROTP::TOTP.new(secret).now)
    first = @user.reload.otp_recovery_codes
    other = ROTP::Base32.random
    assert_nil stale.enable_otp!(other, ROTP::TOTP.new(other).now) { flunk "the block must not run" }, "already on"
    assert_equal first, @user.reload.otp_recovery_codes
    assert_equal secret, @user.otp_secret
  end
end
