module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
    helper_method :authenticated?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private
    def authenticated?
      resume_session
    end

    def require_authentication
      resume_session || request_authentication
    end

    def resume_session
      Current.session ||= find_session_by_cookie
    end

    # A session that can no longer open the admin (expired, or made without the
    # second factor of an account that has it on: Session#usable?) is ended here;
    # a dead cookie is dropped.
    def find_session_by_cookie
      return unless cookies.signed[:session_id]

      session = Session.find_by(id: cookies.signed[:session_id])
      if session.nil? || !session.usable?
        session&.destroy
        cookies.delete(:session_id)
        return nil
      end

      session.touch_last_active!
      session
    end

    def request_authentication
      remember_return_to
      redirect_to new_session_path
    end

    # Only a page you can come back to: a GET, as a local path (a POST's URL can't be
    # revisited, and a full URL would carry whatever Host the request claimed).
    def remember_return_to
      session[:return_to_after_authenticating] = request.fullpath if request.get? || request.head?
    end

    # Back to the page that asked for a login, else the admin (the only reason to sign in).
    def after_authentication_url
      return_to = session.delete(:return_to_after_authenticating)
      return_to.is_a?(String) && return_to.match?(%r{\A/(?![/\\])}) ? return_to : admin_root_path
    end

    # A new Rails session at login (against session fixation), keeping only where to
    # go afterwards.
    def reset_rails_session_keeping_return_to
      return_to = session[:return_to_after_authenticating]
      reset_session
      session[:return_to_after_authenticating] = return_to if return_to
    end

    # two_factor: true once the second factor was checked in this login (the
    # challenge, or turning two-factor on).
    def start_new_session_for(user, two_factor: false)
      reset_rails_session_keeping_return_to
      user.sessions.create!(user_agent: request.user_agent, ip_address: request.remote_ip, last_active_at: Time.current,
                            two_factor_verified_at: (Time.current if two_factor)).tap do |session|
        Current.session = session
        # The cookie lasts no longer than the session can.
        cookies.signed[:session_id] = { value: session.id, httponly: true, same_site: :lax, expires: Session::ABSOLUTE_TIMEOUT }
      end
    end

    def terminate_session
      Current.session.destroy
      cookies.delete(:session_id)
      reset_session # nothing from the signed-in visit stays in the browser's Rails session
    end
end
