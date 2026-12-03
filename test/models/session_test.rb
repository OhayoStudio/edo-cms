require "test_helper"

class SessionTest < ActiveSupport::TestCase
  setup { @user = users(:one) }

  test "a fresh session is not expired" do
    s = @user.sessions.create!(last_active_at: Time.current)
    assert_not s.expired?
  end

  test "expires after the idle timeout (sliding)" do
    s = @user.sessions.create!(last_active_at: (Session::IDLE_TIMEOUT + 1.day).ago)
    assert s.expired?
  end

  test "expires at the absolute timeout even when recently active" do
    s = @user.sessions.create!(last_active_at: Time.current)
    s.update_column(:created_at, (Session::ABSOLUTE_TIMEOUT + 1.day).ago)
    assert s.expired?
  end

  test "touch_last_active! refreshes a stale window but is throttled when fresh" do
    s = @user.sessions.create!(last_active_at: 2.hours.ago)
    s.touch_last_active!
    assert_operator s.reload.last_active_at, :>, 1.minute.ago

    recent = s.last_active_at
    s.touch_last_active! # within throttle window — no write
    assert_equal recent.to_i, s.reload.last_active_at.to_i
  end
end
