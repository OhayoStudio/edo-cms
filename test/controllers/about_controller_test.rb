require "test_helper"

class AboutControllerTest < ActionDispatch::IntegrationTest
  test "should get index" do
    get about_url
    assert_response :success
  end

  test "the RSS link keeps the reader's language" do
    Setting.instance.update!(contact_email: "hello@example.com")
    get about_url(locale: :ja)
    assert_select "a[href='/ja/feed']"
    assert_select "a[href='/feed']", count: 0
  end

  test "the latest articles and their count follow the reader's language" do
    article = articles(:article_published_tech) # English
    get about_url(locale: :ja)
    assert_not_includes assigns(:recent_articles), article
    get about_url(locale: :en)
    assert_includes assigns(:recent_articles), article
  end
end
