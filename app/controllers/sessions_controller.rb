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
      start_new_session_for user
      redirect_to after_authentication_url
    else
      redirect_to new_session_path, alert: "Try another email address or password."
    end
  end

  def destroy
    terminate_session
    redirect_to new_session_path
  end
end
