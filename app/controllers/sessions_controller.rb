class SessionsController < ApplicationController
  include Authentication
  allow_unauthenticated_access only: %i[ new create ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_session_url, alert: "Try again later." }
  # Per account too, so guessing the owner's password from many IPs doesn't help.
  rate_limit to: 30, within: 1.hour, only: :create, name: "per-account",
    by: -> { params[:email_address].to_s.strip.downcase.presence || request.remote_ip },
    with: -> { redirect_to new_session_url, alert: "Too many attempts for this account. Try again later." }

  def new
  end

  def create
    if user = User.authenticate_by(params.permit(:email_address, :password))
      if user.otp_enabled?
        # Password OK; hold the session until the second factor checks out
        # (TwoFactorChallengesController). A fresh Rails session first, so
        # nothing set before the login carries over.
        reset_rails_session_keeping_return_to
        session[:pending_2fa] = { "user_id" => user.id, "token" => user.start_otp_challenge! }
        redirect_to two_factor_challenge_path
      else
        start_new_session_for user
        redirect_to after_authentication_url
      end
    else
      redirect_to new_session_path, alert: "Try another email address or password."
    end
  end

  def destroy
    terminate_session
    redirect_to new_session_path
  end
end
