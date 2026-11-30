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

  test "is served to non-modern user agents without a session cookie" do
    get "/sitemap.xml", headers: { "User-Agent" => "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)" }
    assert_response :success
    get "/sitemap.xml", headers: { "User-Agent" => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/90.0.4430.93 Safari/537.36" }
    assert_response :success
    assert_nil response.headers["Set-Cookie"]
    assert_includes response.headers["Cache-Control"], "public"
  end
end
