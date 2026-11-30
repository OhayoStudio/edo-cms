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
end
