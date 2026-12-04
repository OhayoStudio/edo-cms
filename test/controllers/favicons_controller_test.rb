require "test_helper"

class FaviconsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @setting = Setting.instance
    @setting.favicon.purge if @setting.favicon.attached?
  end

  test "serves the placeholder icon when no favicon is uploaded" do
    get "/favicon.ico"

    assert_response :success
    assert_equal "image/x-icon", response.media_type
    assert_equal Rails.public_path.join("icon.ico").binread, response.body
    assert_includes response.headers["Cache-Control"], "public"
    assert_nil response.headers["Set-Cookie"]
  end

  test "redirects to the favicon uploaded in settings" do
    @setting.favicon.attach(io: file_fixture("logo-wide.png").open, filename: "favicon.png", content_type: "image/png")

    get "/favicon.ico"

    assert_redirected_to rails_blob_path(@setting.favicon, locale: nil)
    follow_redirect!
    follow_redirect! while response.redirect?
    assert_equal file_fixture("logo-wide.png").binread, response.body
  end

  test "is not served as a static file, which would bypass the uploaded favicon" do
    assert_not Rails.public_path.join("favicon.ico").exist?
  end

  test "answers browsers that allow_browser would turn away" do
    get "/favicon.ico", headers: { "User-Agent" => "Mozilla/5.0 (Windows NT 6.1; Trident/7.0; rv:11.0) like Gecko" }
    assert_response :success
  end
end
