require "test_helper"

class Admin::ArticlesControllerTest < ActionDispatch::IntegrationTest
  def sign_in(user = users(:one))
    post session_path, params: { email_address: user.email_address, password: "password" }
  end

  test "a failed save with a new featured image shows the errors instead of crashing" do
    sign_in
    article = articles(:article_published_tech)
    patch admin_article_path(article), params: { article: {
      content: "<p><br></p>",
      featured_image: fixture_file_upload("dummy_video_image.png", "image/png")
    } }
    assert_response :unprocessable_entity
    assert_select "li", text: "Content can't be blank"
  end

  test "the form offers the article's language and saves it" do
    sign_in
    article = articles(:article_published_tech)
    get edit_admin_article_path(article)
    assert_select "select[name='article[language]'] option", count: Article::LANGUAGES.size
    assert_select "select[name='article[language]'] option[selected][value=en]"

    patch admin_article_path(article), params: { article: { language: "ja_en" } }
    assert_equal "ja_en", article.reload.language
  end

  test "a keyword spelled differently from an existing tag reuses that tag" do
    sign_in
    article = articles(:article_published_tech)
    existing = Tag.create!(name: "travel notes")
    assert_no_difference -> { Tag.count } do
      patch admin_article_path(article), params: { article: { meta_keywords: "Travel Notes, travel notes" } }
    end
    assert_equal [ existing ], article.reload.tags.to_a
  end

  test "a keyword that gives no slug is skipped; once the tag exists it is found by name" do
    sign_in
    article = articles(:article_published_tech)
    assert_no_difference -> { Tag.count } do
      patch admin_article_path(article), params: { article: { meta_keywords: "旅の記録" } }
    end
    assert_empty article.reload.tags

    tag = Tag.create!(name: "旅の記録", slug: "travel-journal")
    patch admin_article_path(article), params: { article: { meta_keywords: "旅の記録" } }
    assert_equal [ tag ], article.reload.tags.to_a
  end
end
