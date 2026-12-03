require "test_helper"

class AdminSecurityTest < ActionDispatch::IntegrationTest
  setup { @user = users(:one) }

  def sign_in
    post session_url, params: { email_address: @user.email_address, password: "password" }
  end

  # ── Sessions ──

  test "a login lands on the admin" do
    sign_in
    assert_match %r{/admin(\?|\z)}, response.location
  end

  test "a login that started on an admin page returns there" do
    get admin_videos_url
    sign_in
    assert_match %r{/admin/videos\z}, response.location
  end

  test "an idle session expires" do
    sign_in
    travel Session::IDLE_TIMEOUT + 1.minute do
      get admin_root_url
      assert_match %r{/session/new\b}, response.location
    end
    assert_equal 0, @user.sessions.count
  end

  test "a session ends at the absolute timeout even when active" do
    sign_in
    @user.sessions.last.update_column(:created_at, (Session::ABSOLUTE_TIMEOUT + 1.minute).ago)
    get admin_root_url
    assert_match %r{/session/new\b}, response.location
  end

  test "signing in renews the Rails session" do
    get new_session_url
    before = session.id
    sign_in
    assert_not_equal before, session.id
  end

  # ── Password reset ──

  test "a blank or short new password is refused and the link still works" do
    sign_in
    token = @user.password_reset_token
    patch password_url(token), params: { password: "", password_confirmation: "" }
    assert_match %r{/passwords/[^/]+/edit\b}, response.location
    assert @user.reload.authenticate("password"), "the old password is unchanged"
    assert_equal 1, @user.sessions.count
  end

  test "resetting the password signs out every session" do
    sign_in
    token = @user.password_reset_token
    patch password_url(token), params: { password: "a-new-long-password", password_confirmation: "a-new-long-password" }

    assert_equal 0, @user.sessions.count
    get admin_root_url
    assert_match %r{/session/new\b}, response.location
  end

  # ── Direct uploads (Active Storage) ──

  def direct_upload
    post rails_direct_uploads_url, as: :json,
      params: { blob: { filename: "x.txt", byte_size: 4, checksum: Digest::MD5.base64digest("test"), content_type: "text/plain" } }
  end

  test "direct uploads are refused without a session" do
    assert_no_difference -> { ActiveStorage::Blob.count } do
      direct_upload
    end
    assert_response :unauthorized
  end

  test "direct uploads work for the admin" do
    sign_in
    assert_difference -> { ActiveStorage::Blob.count }, 1 do
      direct_upload
    end
    assert_response :success
  end

  # ── Public pages ──

  test "an unpublished story is not public" do
    get story_url(stories(:story_for_article_draft_lifestyle), locale: :en)
    assert_response :not_found
  end
end
