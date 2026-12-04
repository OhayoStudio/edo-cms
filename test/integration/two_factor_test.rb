require "test_helper"
require "rake"

# Optional two-factor sign-in: off by default, turned on per account from
# Admin → Two-factor, then a code after the password at every sign-in.
class TwoFactorTest < ActionDispatch::IntegrationTest
  setup { @user = users(:one) }

  def enable_two_factor(user = @user)
    user.update!(otp_secret: ROTP::Base32.random, otp_enabled: true)
    user.generate_recovery_codes!
  end

  def sign_in_with_password(user = @user, password: "password")
    post session_path, params: { email_address: user.email_address, password: password }
  end

  # Redirects carry the default ?locale=; compare the path.
  def assert_redirect_path(path, message = nil)
    assert_response :redirect, message
    assert_equal path, URI(response.location).path, message
  end

  def current_code(user = @user)
    user.reload.otp.now
  end

  # ── Off (the default) ──

  test "an account without two-factor signs in with the password alone" do
    sign_in_with_password
    get admin_articles_path
    assert_response :success
  end

  # ── The login's second step ──

  test "with two-factor on, the password alone doesn't open the admin" do
    enable_two_factor
    sign_in_with_password
    assert_redirect_path two_factor_challenge_path

    get admin_articles_path
    assert_redirect_path new_session_path
    assert_nil cookies[:session_id].presence
  end

  test "a code after the password opens the admin" do
    enable_two_factor
    get admin_videos_path # remembered as the page to return to
    sign_in_with_password
    post two_factor_challenge_path, params: { code: current_code }
    assert_match %r{/admin/videos\z}, response.location

    get admin_articles_path
    assert_response :success
    assert @user.sessions.last.two_factor_verified_at
  end

  test "a recovery code works once in place of a code" do
    codes = enable_two_factor
    sign_in_with_password
    post two_factor_challenge_path, params: { code: codes.first }
    get admin_articles_path
    assert_response :success

    delete session_path
    sign_in_with_password
    post two_factor_challenge_path, params: { code: codes.first }
    assert_redirect_path two_factor_challenge_path
  end

  test "a code can't be used for a second login" do
    enable_two_factor
    code = current_code
    sign_in_with_password
    post two_factor_challenge_path, params: { code: code }
    delete session_path

    sign_in_with_password
    post two_factor_challenge_path, params: { code: code }
    assert_redirect_path two_factor_challenge_path
  end

  test "a login whose challenge was closed while its code was checked gets no session" do
    enable_two_factor
    sign_in_with_password
    code = current_code
    # A password reset lands while the code is being checked: simulate it by
    # closing the challenge right after the attempt is claimed.
    user_class = User
    original = user_class.instance_method(:claim_otp_challenge_attempt!)
    user_class.define_method(:claim_otp_challenge_attempt!) { |t| original.bind_call(self, t).tap { clear_otp_challenge! } }
    assert_no_difference -> { Session.count } do
      post two_factor_challenge_path, params: { code: code }
    end
    assert_redirect_path new_session_path
    assert_nil cookies[:session_id].presence
  ensure
    user_class.define_method(:claim_otp_challenge_attempt!, original)
  end

  test "too many wrong codes send you back to the password" do
    enable_two_factor
    sign_in_with_password
    (User::MAX_CHALLENGE_FAILURES - 1).times do
      post two_factor_challenge_path, params: { code: "000000" }
      assert_redirect_path two_factor_challenge_path
    end
    post two_factor_challenge_path, params: { code: "000000" }
    assert_redirect_path new_session_path

    post two_factor_challenge_path, params: { code: current_code }
    assert_redirect_path new_session_path, "the spent challenge stays closed"
  end

  test "the challenge expires" do
    enable_two_factor
    sign_in_with_password
    travel User::CHALLENGE_TTL + 1.second do
      post two_factor_challenge_path, params: { code: current_code }
      assert_redirect_path new_session_path
    end
  end

  test "the code form needs a correct password first" do
    get two_factor_challenge_path
    assert_redirect_path new_session_path

    enable_two_factor
    sign_in_with_password(password: "wrong")
    get two_factor_challenge_path
    assert_redirect_path new_session_path
  end

  test "the code form is announced and labelled" do
    enable_two_factor
    sign_in_with_password
    get two_factor_challenge_path
    assert_select "input#code[autocomplete=one-time-code][aria-describedby=code_hint]"
    assert_select "label[for=code]"
  end

  # ── Turning it on ──

  # The pending secret shown on the setup page.
  def pending_secret
    css_select("code").first.text.strip
  end

  test "the setup page shows a QR code and the key, and stores nothing on the account" do
    sign_in_with_password
    get admin_two_factor_path
    assert_response :success
    assert_select "svg"
    assert_match(/\A[A-Z2-7]{32}\z/, pending_secret)
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_select "meta[name=turbo-cache-control][content=no-cache]"
    assert_nil @user.reload.otp_secret, "opening the page writes nothing"

    first = pending_secret
    get admin_two_factor_path
    assert_equal first, pending_secret, "the same secret until it's confirmed"
  end

  test "a secret seen from another session can't be the one that gets confirmed" do
    sign_in_with_password
    get admin_two_factor_path
    stolen = pending_secret

    other = open_session
    other.post session_path, params: { email_address: @user.email_address, password: "password" }
    other.get admin_two_factor_path
    owners = other.css_select("code").first.text.strip
    assert_not_equal stolen, owners

    other.post admin_two_factor_path, params: { password: "password", code: ROTP::TOTP.new(stolen).now }
    assert_not @user.reload.otp_enabled?
  end

  test "confirming without a setup page in this session asks to scan the new code" do
    sign_in_with_password
    post admin_two_factor_path, params: { password: "password", code: "123456" }
    assert_redirect_path admin_two_factor_path
    assert_equal I18n.t("admin.two_factor.flash.setup_expired"), flash[:alert]
    assert_not @user.reload.otp_enabled?
  end

  test "turning it on needs the password and a code, then shows the recovery codes once" do
    sign_in_with_password
    other_session = @user.sessions.create!
    get admin_two_factor_path
    totp = ROTP::TOTP.new(pending_secret)

    post admin_two_factor_path, params: { password: "wrong", code: totp.now }
    assert_redirect_path admin_two_factor_path
    assert_not @user.reload.otp_enabled?

    post admin_two_factor_path, params: { password: "password", code: "000000" }
    assert_not @user.reload.otp_enabled?

    post admin_two_factor_path, params: { password: "password", code: totp.now }
    assert_response :success
    assert @user.reload.otp_enabled?
    assert_select "[data-recovery-code]", count: User::RECOVERY_CODE_COUNT
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_select "meta[name=turbo-cache-control][content=no-cache]"

    assert_not Session.exists?(other_session.id), "other sessions are signed out"
    get admin_articles_path
    assert_response :success, "this browser stays signed in"
  end

  # ── Once on ──

  def sign_in_fully
    enable_two_factor
    sign_in_with_password
    post two_factor_challenge_path, params: { code: current_code }
    @user.update_column(:otp_last_used_at, nil) # let the next form reuse a code
  end

  test "new recovery codes need the password and a code" do
    sign_in_fully
    before = @user.reload.otp_recovery_codes

    post recovery_codes_admin_two_factor_path, params: { password: "wrong", code: current_code }
    assert_equal before, @user.reload.otp_recovery_codes
    post recovery_codes_admin_two_factor_path, params: { password: "password", code: "000000" }
    assert_equal before, @user.reload.otp_recovery_codes

    post recovery_codes_admin_two_factor_path, params: { password: "password", code: current_code }
    assert_response :success
    assert_not_equal before, @user.reload.otp_recovery_codes
    assert @user.otp_enabled?
  end

  test "turning it off needs the password and a code" do
    sign_in_fully

    delete admin_two_factor_path, params: { password: "password", code: "000000" }
    assert @user.reload.otp_enabled?

    delete admin_two_factor_path, params: { password: "password", code: current_code }
    assert_redirect_path admin_two_factor_path
    assert_not @user.reload.otp_enabled?
  end

  test "turning it off: a wrong password fails, a recovery code works" do
    codes = enable_two_factor
    sign_in_with_password
    post two_factor_challenge_path, params: { code: codes.first }

    delete admin_two_factor_path, params: { password: "wrong", code: codes.second }
    assert @user.reload.otp_enabled?

    delete admin_two_factor_path, params: { password: "password", code: codes.second }
    assert_not @user.reload.otp_enabled?
  end

  test "a pending login can't finish once two-factor is turned off elsewhere" do
    enable_two_factor
    sign_in_with_password
    @user.disable_otp!
    get two_factor_challenge_path
    assert_redirect_path new_session_path
  end

  test "a session from before two-factor was turned on is signed out" do
    sign_in_with_password
    enable_two_factor # e.g. turned on from another browser
    get admin_articles_path
    assert_redirect_path new_session_path
  end

  test "uploads follow the same rule" do
    sign_in_with_password
    enable_two_factor
    get root_path
    token = css_select("meta[name=csrf-token]").first&.[]("content")
    post rails_direct_uploads_path, params: { blob: { filename: "a.png", byte_size: 1, checksum: "x", content_type: "image/png" } },
                                    headers: { "X-CSRF-Token" => token.to_s }, as: :json
    assert_response :unauthorized
  end

  test "a password reset leaves two-factor on and drops a login waiting on a code" do
    enable_two_factor
    sign_in_with_password
    assert_redirect_path two_factor_challenge_path
    token = @user.password_reset_token
    patch password_path(token), params: { password: "a-new-long-password", password_confirmation: "a-new-long-password" }
    assert @user.reload.otp_enabled?
    assert_nil @user.otp_challenge_digest
    get two_factor_challenge_path
    assert_redirect_path new_session_path

    sign_in_with_password(password: "a-new-long-password")
    assert_redirect_path two_factor_challenge_path
  end

  # ── Keys missing ──

  test "without encryption keys the setup page explains what to do" do
    config = ActiveRecord::Encryption.config
    saved = config.primary_key
    config.primary_key = nil
    sign_in_with_password
    get admin_two_factor_path
    assert_response :success
    assert_select "[role=status] code", text: "bin/rails db:encryption:init"

    post admin_two_factor_path, params: { password: "password", code: "123456" }
    assert_redirect_path admin_two_factor_path
  ensure
    config.primary_key = saved
  end

  # ── Locked out ──

  test "the rake task turns two-factor off and signs the account out" do
    enable_two_factor
    @user.sessions.create!(two_factor_verified_at: Time.current)
    Rails.application.load_tasks unless Rake::Task.task_defined?("users:disable_two_factor")

    ENV["EMAIL"] = @user.email_address.upcase
    assert_output(/is off for/) { Rake::Task["users:disable_two_factor"].execute }
    @user.reload
    assert_not @user.otp_enabled?
    assert_empty @user.sessions
  ensure
    ENV.delete("EMAIL")
  end

  test "two-factor codes are filtered from the logs, other *_code params are not" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    filtered = filter.filter("code" => "123456", "region_code" => "tokyo")
    assert_equal "[FILTERED]", filtered["code"]
    assert_equal "tokyo", filtered["region_code"]
  end
end
