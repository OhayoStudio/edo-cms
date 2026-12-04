class Admin::TwoFactorController < Admin::BaseController
  # Optional two-factor sign-in for the signed-in admin: turn it on (scan a QR
  # code, confirm with a code and the password), make new recovery codes, or
  # turn it off. Each change needs the password and a code, so a stolen
  # session can't enroll its own authenticator or remove the second factor.
  before_action :require_encryption_keys, except: :show

  # Each action checks the password and a code: limited like the login.
  rate_limit to: 10, within: 3.minutes, only: %i[create destroy recovery_codes],
    with: -> { redirect_to admin_two_factor_path, alert: t("admin.two_factor.flash.too_many") }
  rate_limit to: 20, within: 1.hour, only: %i[create destroy recovery_codes], name: "per-account",
    by: -> { Current.user&.id || request.remote_ip },
    with: -> { redirect_to admin_two_factor_path, alert: t("admin.two_factor.flash.too_many") }

  def show
    @user = Current.user
    return if @user.otp_enabled? || !User.two_factor_available?

    # Pending enrollment: a secret kept in this browser's (encrypted) Rails
    # session until it's confirmed, never on the account (see
    # User#otp_provisioning_uri). The page shows it, so it's never cached
    # (and Turbo keeps no copy: see the view).
    response.headers["Cache-Control"] = "no-store"
    @pending_secret = session[:pending_otp_secret] ||= ROTP::Base32.random
    @qr_svg = RQRCode::QRCode.new(@user.otp_provisioning_uri(@pending_secret))
                             .as_svg(module_size: 4, use_path: true, viewbox: true)
                             .html_safe
  end

  # Check the password and a code against the pending secret, then turn
  # two-factor on. The current session is replaced by one that passed the
  # second factor, and every other session of this account is signed out.
  def create
    @user = Current.user
    return redirect_to admin_two_factor_path, notice: t("admin.two_factor.flash.already_on") if @user.otp_enabled?

    # The page that showed the secret was opened in another session (or before
    # a sign-in reset this one): its QR code is no longer the one to confirm.
    if session[:pending_otp_secret].blank?
      return redirect_to admin_two_factor_path, alert: t("admin.two_factor.flash.setup_expired")
    end

    unless @user.authenticate(params[:password].to_s)
      return redirect_to admin_two_factor_path, alert: t("admin.two_factor.flash.wrong_password_still_off")
    end

    # All or nothing (User#enable_otp!): two-factor on with its recovery codes,
    # this browser on a session that passed it, the account's other sessions gone.
    @recovery_codes = @user.enable_otp!(session[:pending_otp_secret], params[:code]) do
      start_new_session_for @user, two_factor: true # also drops the pending secret
      @user.sessions.where.not(id: Current.session.id).destroy_all
    end

    if @recovery_codes
      render_recovery_codes
    elsif @user.otp_enabled? # another submit turned it on first (enable_otp! reloaded the row)
      session.delete(:pending_otp_secret) # now the live secret: don't keep it in the cookie
      redirect_to admin_two_factor_path, notice: t("admin.two_factor.flash.already_on")
    else
      redirect_to admin_two_factor_path, alert: t("admin.two_factor.flash.code_mismatch")
    end
  end

  # New recovery codes, keeping two-factor on: needs the password and a current code.
  def recovery_codes
    @user = Current.user
    if @user.otp_enabled? && @user.authenticate(params[:password].to_s) && @user.verify_otp(params[:code]) &&
       (@recovery_codes = @user.generate_recovery_codes!)
      render_recovery_codes
    else
      redirect_to admin_two_factor_path, alert: t("admin.two_factor.flash.wrong_password_or_code_codes_unchanged")
    end
  end

  # Turn it off: needs the password and a code (authenticator or recovery).
  def destroy
    @user = Current.user
    if @user.otp_enabled? && @user.authenticate(params[:password].to_s) && @user.verify_second_factor(params[:code])
      @user.disable_otp!
      redirect_to admin_two_factor_path, notice: t("admin.two_factor.flash.turned_off")
    else
      redirect_to admin_two_factor_path, alert: t("admin.two_factor.flash.wrong_password_or_code_still_on")
    end
  end

  private

  def require_encryption_keys
    redirect_to admin_two_factor_path unless User.two_factor_available?
  end

  # The codes are shown once, in the response to the form that made them (the
  # forms post without Turbo, which would drop a non-redirect response). Never cached.
  def render_recovery_codes
    response.headers["Cache-Control"] = "no-store"
    render :recovery_codes
  end
end
