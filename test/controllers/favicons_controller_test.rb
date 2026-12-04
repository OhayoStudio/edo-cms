require "test_helper"

class FaviconsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @setting = Setting.instance
    @setting.favicon.purge if @setting.favicon.attached?
  end

  def upload_favicon
    @setting.favicon.attach(io: file_fixture("logo-wide.png").open, filename: "favicon.png", content_type: "image/png")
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
    upload_favicon

    get "/favicon.ico"

    assert_redirected_to rails_blob_path(@setting.favicon, locale: nil)
    assert_nil response.headers["Set-Cookie"]
    follow_redirect! while response.redirect?
    assert_equal file_fixture("logo-wide.png").binread, response.body
  end

  test "the redirect is not cached, so a replaced favicon shows at once" do
    upload_favicon

    get "/favicon.ico"

    cache_control = response.headers["Cache-Control"].to_s
    assert_not_includes cache_control, "public"
    assert_no_match(/max-age=[1-9]/, cache_control)
  end

  test "a locale param changes nothing and sets no cookie" do
    get "/favicon.ico?locale=ja"
    assert_response :success
    assert_nil response.headers["Set-Cookie"]
    assert_includes response.headers["Cache-Control"], "public"

    upload_favicon
    get "/favicon.ico?locale=ja"
    assert_redirected_to rails_blob_path(@setting.favicon, locale: nil)
    assert_nil response.headers["Set-Cookie"]
  end

  test "is not served as a static file, which would bypass the uploaded favicon" do
    assert_not Rails.public_path.join("favicon.ico").exist?
  end

  test "answers browsers that allow_browser would turn away" do
    get "/favicon.ico", headers: { "User-Agent" => "Mozilla/5.0 (Windows NT 6.1; Trident/7.0; rv:11.0) like Gecko" }
    assert_response :success
  end
end
