require "test_helper"

# The websocket follows the admin's rules (Session#usable?).
class ApplicationCable::ConnectionTest < ActionCable::Connection::TestCase
  setup { @user = users(:one) }

  def connect_with(session)
    cookies.signed[:session_id] = session.id
    connect
  end

  test "connects with a live session" do
    connect_with(@user.sessions.create!(last_active_at: Time.current))
    assert_equal @user, connection.current_user
  end

  test "rejects an expired session" do
    session = @user.sessions.create!(last_active_at: Session::IDLE_TIMEOUT.ago - 1.minute)
    assert_reject_connection { connect_with(session) }
  end

  test "rejects a session made without the second factor of an account that has it on" do
    session = @user.sessions.create!(last_active_at: Time.current)
    @user.update!(otp_secret: ROTP::Base32.random, otp_enabled: true)
    assert_reject_connection { connect_with(session) }
  end

  test "connects with a session that passed the second factor" do
    @user.update!(otp_secret: ROTP::Base32.random, otp_enabled: true)
    connect_with(@user.sessions.create!(last_active_at: Time.current, two_factor_verified_at: Time.current))
    assert_equal @user, connection.current_user
  end

  test "rejects no session" do
    assert_reject_connection { connect }
  end
end
