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

  test "signing out ends the session and the Rails session" do
    sign_in
    delete session_url
    assert_equal 0, @user.sessions.count
    get admin_root_url
    assert_match %r{/session/new\b}, response.location
  end

  test "a cookie for a deleted session is dropped" do
    sign_in
    @user.sessions.destroy_all
    get admin_root_url
    assert_match %r{/session/new\b}, response.location
    assert_equal "", cookies[:session_id].to_s
  end

  test "the session cookie expires with the session" do
    sign_in
    set_cookie = Array(response.headers["Set-Cookie"]).join("\n")
    assert_match(/session_id=[^\n]*expires=/i, set_cookie)
  end

  test "a page left by a form post is not remembered for after the login" do
    post admin_articles_url, params: { article: { title: "x" } }
    sign_in
    assert_match %r{/admin(\?|\z)}, response.location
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

  test "a short password is refused and the same link still resets it" do
    token = @user.password_reset_token
    patch password_url(token), params: { password: "short-pass1", password_confirmation: "short-pass1" }
    assert @user.reload.authenticate("password"), "the old password is unchanged"

    patch password_url(token), params: { password: "a-new-long-password", password_confirmation: "a-new-long-password" }
    assert @user.reload.authenticate("a-new-long-password")
  end

  test "a password of spaces is refused" do
    token = @user.password_reset_token
    patch password_url(token), params: { password: " " * 12, password_confirmation: " " * 12 }
    assert @user.reload.authenticate("password")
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

  # By id: StoriesController#show finds stories by id (Story#to_param is the slug).
  test "an unpublished story is not public, a published one is" do
    get story_url(id: stories(:story_for_article_draft_lifestyle).id, locale: :en, format: :json)
    assert_response :not_found

    get story_url(id: stories(:story_for_article_published_tech).id, locale: :en, format: :json)
    assert_response :success
  end
end
