require "test_helper"

class SitemapsControllerTest < ActionDispatch::IntegrationTest
  test "serves sitemap.xml listing both locales with hreflang alternates" do
    get "/sitemap.xml"
    assert_response :success
    assert_equal "application/xml", response.media_type

    doc = Nokogiri::XML(response.body)
    locs = doc.xpath("//xmlns:url/xmlns:loc").map(&:text)
    assert locs.any? { |l| l.end_with?("/en") }
    assert locs.any? { |l| l.end_with?("/ja") }
    assert locs.any? { |l| l.end_with?("/en/privacy") }
    assert locs.any? { |l| l.end_with?("/ja/privacy") }
    assert locs.any? { |l| l.end_with?("/en/videos") }
    assert_equal locs.uniq, locs, "no duplicate <loc> entries"
    assert doc.xpath("//xhtml:link[@hreflang='x-default']", "xhtml" => "http://www.w3.org/1999/xhtml").any?
  end

  test "omits unpublished articles and videos" do
    get "/sitemap.xml"
    locs = Nokogiri::XML(response.body).xpath("//xmlns:url/xmlns:loc").map(&:text)

    assert locs.any? { |l| l.end_with?("/articles/#{articles(:article_published_tech).slug}") }
    assert_not locs.any? { |l| l.end_with?("/articles/#{articles(:article_draft_lifestyle).slug}") }, "draft article"

    assert locs.any? { |l| l.end_with?("/videos/#{videos(:video_intro_rails).slug}") }
    assert_not locs.any? { |l| l.end_with?("/videos/#{videos(:video_unlisted_tutorial).slug}") }, "video without a published story"

    stories(:story_for_video_api_design).update!(is_published: false)
    get "/sitemap.xml"
    locs = Nokogiri::XML(response.body).xpath("//xmlns:url/xmlns:loc").map(&:text)
    assert_not locs.any? { |l| l.end_with?("/videos/#{videos(:video_api_design).slug}") }, "video with an unpublished story"
  end

  test "omits inactive and deleted categories, tags and authors" do
    tag_with_two_articles(tags(:tag_ruby))
    tag_with_two_articles(tags(:tag_deleted))
    get "/sitemap.xml"
    locs = Nokogiri::XML(response.body).xpath("//xmlns:url/xmlns:loc").map(&:text)

    assert locs.any? { |l| l.end_with?("/categories/#{categories(:category_technology).slug}") }
    assert_not locs.any? { |l| l.end_with?("/categories/#{categories(:category_inactive).slug}") }, "inactive category"
    assert_not locs.any? { |l| l.end_with?("/categories/#{categories(:category_deleted).slug}") }, "deleted category"

    assert locs.any? { |l| l.end_with?("/tags/#{tags(:tag_ruby).slug}") }
    assert_not locs.any? { |l| l.end_with?("/tags/#{tags(:tag_deleted).slug}") }, "deleted tag"

    assert locs.any? { |l| l.end_with?("/authors/#{authors(:author_jane).id}") }
    assert_not locs.any? { |l| l.end_with?("/authors/#{authors(:author_inactive).id}") }, "inactive author"
    assert_not locs.any? { |l| l.end_with?("/authors/#{authors(:author_deleted).id}") }, "deleted author"

    # Active but soft-deleted: only not_deleted keeps this one out.
    authors(:author_john).update_columns(deleted_at: Time.current)
    get "/sitemap.xml"
    locs = Nokogiri::XML(response.body).xpath("//xmlns:url/xmlns:loc").map(&:text)
    assert_not locs.any? { |l| l.end_with?("/authors/#{authors(:author_john).id}") }, "active author that was deleted"
  end

  test "lists only tags that group more than one published article" do
    tags(:tag_rails).articles << articles(:article_published_tech)
    tags(:tag_javascript).articles << [ articles(:article_published_tech), articles(:article_draft_lifestyle) ]
    tag_with_two_articles(tags(:tag_ruby))

    get "/sitemap.xml"
    locs = Nokogiri::XML(response.body).xpath("//xmlns:url/xmlns:loc").map(&:text)
    assert locs.any? { |l| l.end_with?("/tags/#{tags(:tag_ruby).slug}") }
    assert_not locs.any? { |l| l.end_with?("/tags/#{tags(:tag_rails).slug}") }, "one article"
    assert_not locs.any? { |l| l.end_with?("/tags/#{tags(:tag_javascript).slug}") }, "one published, one draft"
    assert_not locs.any? { |l| l.end_with?("/tags/#{tags(:tag_travel).slug}") }, "no articles"
  end

  test "a locale param does not set a cookie on the publicly cached response" do
    get "/sitemap.xml?locale=ja"
    assert_response :success
    assert_nil response.headers["Set-Cookie"]
    assert_includes response.headers["Cache-Control"], "public"
  end

  test "is served to non-modern user agents without a session cookie" do
    get "/sitemap.xml", headers: { "User-Agent" => "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)" }
    assert_response :success
    get "/sitemap.xml", headers: { "User-Agent" => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/90.0.4430.93 Safari/537.36" }
    assert_response :success
    assert_nil response.headers["Set-Cookie"]
    assert_includes response.headers["Cache-Control"], "public"
  end

  private

  def tag_with_two_articles(tag)
    second = articles(:article_review_general)
    second.update_columns(status: "published", published_at: 1.day.ago)
    tag.articles = [ articles(:article_published_tech), second ]
  end

  def sitemap_paths
    get "/sitemap.xml"
    Nokogiri::XML(response.body).xpath("//xmlns:url/xmlns:loc").map { |l| URI(l.text).path }
  end

  test "a tag page is listed only in the locales where it groups several readable articles" do
    tag = tags(:tag_ruby)
    tag_with_two_articles(tag) # both English
    paths = sitemap_paths
    assert_includes paths, "/en/tags/#{tag.slug}"
    assert_not_includes paths, "/ja/tags/#{tag.slug}", "no Japanese reader would see these articles"

    tag.articles.first.update_columns(language: "ja_en")
    tag.articles.second.update_columns(language: "ja")
    paths = sitemap_paths
    assert_includes paths, "/ja/tags/#{tag.slug}"
    assert_not_includes paths, "/en/tags/#{tag.slug}", "only one English-readable article left"
  end

  test "lists an article only under its own language" do
    article = articles(:article_published_tech)
    paths = sitemap_paths
    assert_includes paths, "/en/articles/#{article.slug}"
    assert_not_includes paths, "/ja/articles/#{article.slug}"

    article.update!(language: "ja")
    paths = sitemap_paths
    assert_includes paths, "/ja/articles/#{article.slug}"
    assert_not_includes paths, "/en/articles/#{article.slug}"
  end

  test "a bilingual article is listed once, under its primary language" do
    article = articles(:article_published_tech)
    article.update!(language: "ja_en")
    paths = sitemap_paths
    assert_equal 1, paths.count { |p| p.end_with?("/articles/#{article.slug}") }
    assert_includes paths, "/ja/articles/#{article.slug}"
  end

  test "a category page is listed only in the locales where it has readable articles" do
    category = articles(:article_published_tech).category
    Article.published.where(category: category).update_all(language: "en")
    paths = sitemap_paths
    assert_includes paths, "/en/categories/#{category.slug}"
    assert_not_includes paths, "/ja/categories/#{category.slug}"
  end
end
