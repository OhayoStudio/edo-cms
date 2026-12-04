require "test_helper"

class UserTwoFactorTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @user.start_otp_enrollment!
  end

  def code_at(time) = @user.otp.at(time)

  test "the secret is encrypted at rest" do
    raw = User.connection.select_value("SELECT otp_secret FROM users WHERE id = #{@user.id}")
    assert_not_equal @user.otp_secret, raw
    assert_equal @user.otp_secret, @user.reload.otp_secret
  end

  test "the authenticator app shows the site name" do
    Setting.instance.update!(site_name: "Example Journal")
    assert_includes @user.otp_provisioning_uri, "issuer=Example%20Journal"
  end

  test "a current code works, and only once" do
    code = @user.otp.now
    assert @user.verify_otp(code)
    assert_not @user.reload.verify_otp(code), "a code must not work twice"
  end

  test "codes from just before and after are accepted, older ones are not" do
    assert @user.verify_otp(code_at(Time.current - 30))
    @user.update_column(:otp_last_used_at, nil)
    assert @user.reload.verify_otp(code_at(Time.current + 30))
    @user.update_column(:otp_last_used_at, nil)
    assert_not @user.reload.verify_otp(code_at(Time.current - 120))
  end

  test "blank, non-string and wrong codes fail" do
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
    (User::MAX_CHALLENGE_FAILURES - 1).times { assert_not @user.record_otp_challenge_failure! }
    assert @user.record_otp_challenge_failure!
    assert_not @user.otp_challenge_open?(token)
  end

  test "turning it off clears the secret and the codes" do
    @user.enable_otp!
    @user.generate_recovery_codes!
    @user.disable_otp!
    @user.reload
    assert_not @user.otp_enabled?
    assert_nil @user.otp_secret
    assert_empty @user.otp_recovery_codes
  end

  test "a session made without the second factor stops working once it's on" do
    plain = @user.sessions.create!
    verified = @user.sessions.create!(two_factor_verified_at: Time.current)
    assert plain.usable?

    @user.enable_otp!
    assert_not plain.reload.usable?
    assert verified.reload.usable?
  end
end
