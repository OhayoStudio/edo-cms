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

  test "a session created without an activity time gets one" do
    assert_not_nil @user.sessions.create!.last_active_at
  end

  test "touch_last_active! refreshes a stale window but is throttled when fresh" do
    s = @user.sessions.create!(last_active_at: 2.hours.ago)
    s.touch_last_active!
    assert_operator s.reload.last_active_at, :>, 1.minute.ago

    recent = s.reload.last_active_at
    travel 30.minutes do
      s.touch_last_active! # within throttle window — no write
    end
    assert_equal recent, s.reload.last_active_at
  end
end
