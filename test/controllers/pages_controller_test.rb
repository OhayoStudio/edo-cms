require "test_helper"

class PagesControllerTest < ActionDispatch::IntegrationTest
  # pages#show backs both /terms and /privacy; url_for used to resolve the
  # privacy page's canonical and hreflang links to /terms.
  test "privacy page declares its own canonical and language versions" do
    get "/en/privacy"
    assert_response :success
    assert_select "link[rel=canonical][href$='/en/privacy']"
    assert_select "link[rel=alternate][hreflang=ja][href$='/ja/privacy']"
    assert_select "link[rel=alternate][hreflang='x-default'][href$='/en/privacy']"
  end

  # Rails strips the trailing slash from the request path before the
  # helper sees it; this pins that so the canonical keeps matching
  # /sitemap.xml.
  test "a trailing slash does not change the canonical" do
    get "/en/privacy/"
    assert_response :success
    assert_select "link[rel=canonical][href$='/en/privacy']"
  end

  # A page written in one language renders that text at every locale.
  test "a single-locale page has no alternates and one canonical" do
    with_available_locales([ :en ]) do
      %w[en ja].each do |locale|
        get "/#{locale}/privacy"
        assert_response :success
        assert_select "link[rel=alternate][hreflang]", 0
        assert_select "link[rel=canonical][href$='/en/privacy']"
      end
    end
  end

  # With a third site locale, a page written in two must not advertise
  # the third: /sitemap.xml lists only the locales with a source file.
  test "alternates list only the locales the page is written in" do
    site_locales = I18n.available_locales
    I18n.available_locales = site_locales + [ :fr ]
    with_available_locales([ :en, :ja ]) do
      get "/en/privacy"
      assert_response :success
      assert_select "link[rel=alternate][hreflang=en]", 1
      assert_select "link[rel=alternate][hreflang=ja]", 1
      assert_select "link[rel=alternate][hreflang=fr]", 0
    end
  ensure
    I18n.available_locales = site_locales
  end

  test "sign-in and password forms have no language versions and are not indexed" do
    token = users(:one).password_reset_token
    [ new_session_path, new_password_path, edit_password_path(token) ].each do |path|
      get path
      assert_response :success, path
      assert_select "link[rel=alternate][hreflang]", 0
      assert_select "meta[name=robots][content=noindex]"
    end
  end

  private

  # Minitest 6 ships without Object#stub.
  def with_available_locales(locales)
    original = PagesController.method(:available_locales)
    PagesController.define_singleton_method(:available_locales) { |_slug| locales }
    yield
  ensure
    PagesController.define_singleton_method(:available_locales, original)
  end
end
