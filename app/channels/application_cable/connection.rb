module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    def connect
      set_current_user || reject_unauthorized_connection
    end

    private
      # Same rule as the admin: a live (not expired) session.
      def set_current_user
        return unless cookies.signed[:session_id]

        session = Session.find_by(id: cookies.signed[:session_id])
        return if session.nil? || session.expired?

        self.current_user = session.user
      end
  end
end
