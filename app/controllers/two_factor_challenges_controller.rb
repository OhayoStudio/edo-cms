class TwoFactorChallengesController < ApplicationController
  include Authentication
  allow_unauthenticated_access
  before_action :require_pending_user

  # For an account with two-factor on, a correct password opens a challenge
  # (SessionsController#create): the browser keeps a random token, the server
  # keeps its digest, when it began and the wrong codes so far
  # (User#start_otp_challenge!). It lasts User::CHALLENGE_TTL and allows
  # User::MAX_CHALLENGE_FAILURES wrong codes; after either, the password has to
  # be entered again. Being on the server, the count can't be reset by
  # replaying an older cookie.

  # Per IP, like the password step, and per account, so spreading guesses over
  # many IPs doesn't help.
  rate_limit to: 10, within: 3.minutes, only: :create,
    with: -> { redirect_to new_session_url, alert: "Try again later." }
  rate_limit to: 20, within: 1.hour, only: :create, name: "per-account",
    by: -> { session.dig(:pending_2fa, "user_id") || request.remote_ip },
    with: -> { redirect_to new_session_url, alert: "Too many attempts for this account. Try again in an hour." }

  # The code form, shown after a correct password.
  def show
  end

  # A TOTP code or a one-time recovery code, then the session starts.
  # Each try takes one of the challenge's attempts first (atomically), so
  # parallel requests can't get more tries than the limit.
  def create
    token = session[:pending_2fa]["token"]
    unless @pending_user.claim_otp_challenge_attempt!(token)
      session.delete(:pending_2fa)
      return redirect_to new_session_path, alert: "Too many wrong codes. Sign in again."
    end

    if @pending_user.verify_second_factor(params[:code])
      session.delete(:pending_2fa)
      # Only the request that closes this login's challenge gets a session: not
      # a second one carrying another valid code, nor one still checking its
      # code while a password reset closed the challenge. Under the row lock,
      # so a reset (which takes it too) can't fall between the two steps.
      signed_in = @pending_user.with_lock do
        @pending_user.consume_otp_challenge!(token) && start_new_session_for(@pending_user, two_factor: true)
      end
      if signed_in
        redirect_to after_authentication_url
      else
        redirect_to new_session_path, alert: "Sign in again."
      end
    elsif !@pending_user.reload.otp_challenge_open?(token)
      # Spent: it stays closed (no clear, which could cut short a parallel try).
      session.delete(:pending_2fa)
      redirect_to new_session_path, alert: "Too many wrong codes. Sign in again."
    else
      redirect_to two_factor_challenge_path, alert: "That code didn't work. Try again, or use a recovery code."
    end
  end

  private

  # Past the password, with no session yet. No open challenge (none, expired,
  # spent, or replaced by a newer login) → back to the sign-in form.
  def require_pending_user
    pending = session[:pending_2fa]
    user = User.find_by(id: pending["user_id"]) if pending.is_a?(Hash)
    if user&.otp_challenge_open?(pending["token"])
      @pending_user = user
    else
      session.delete(:pending_2fa)
      redirect_to new_session_path, alert: (pending ? "That took too long, or the code was wrong too often. Sign in again." : nil)
    end
  end
end
