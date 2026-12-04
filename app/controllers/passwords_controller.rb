class PasswordsController < ApplicationController
  include Authentication
  allow_unauthenticated_access
  # Reset emails are requested without signing in: throttle abuse and address probing.
  rate_limit to: 5, within: 1.hour, only: :create, with: -> { redirect_to new_password_url, alert: "Try again later." }
  before_action :set_user_by_token, only: %i[ edit update ]

  def new
  end

  def create
    if user = User.find_by(email_address: params[:email_address])
      PasswordsMailer.reset(user).deliver_later
    end

    redirect_to new_session_path, notice: "Password reset instructions sent (if user with that email address exists)."
  end

  def edit
  end

  def update
    # Both must be plain strings: a hash or a missing confirmation would let
    # update skip the change or the confirmation check.
    password, confirmation = params[:password], params[:password_confirmation]
    if !password.is_a?(String) || password.blank? || password.length < User::PASSWORD_MIN_LENGTH
      # has_secure_password ignores a blank password on update: without this check an
      # empty form would "succeed" and leave the old password (and this link) working.
      redirect_to edit_password_path(params[:token]), alert: "Use at least #{User::PASSWORD_MIN_LENGTH} characters."
    elsif confirmation.is_a?(String) && @user.update(password: password, password_confirmation: confirmation)
      # A reset is often a response to a leak: sign out everywhere.
      # A reset doesn't touch two-factor: the next sign-in still asks for a
      # code. Any login half-way through its second step is dropped.
      @user.sessions.destroy_all
      @user.clear_otp_challenge!
      redirect_to new_session_path, notice: "Password has been reset."
    else
      redirect_to edit_password_path(params[:token]), alert: @user.errors.full_messages.to_sentence.presence || "Passwords did not match."
    end
  end

  private
    def set_user_by_token
      @user = User.find_by_password_reset_token!(params[:token])
    rescue ActiveSupport::MessageVerifier::InvalidSignature
      redirect_to new_password_path, alert: "Password reset link is invalid or has expired."
    end
end
