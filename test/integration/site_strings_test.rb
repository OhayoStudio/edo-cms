require "test_helper"

# The public pages around the content follow the page's language. Only what
# editors write (articles, categories, tags) stays in the language it was
# written in.
class SiteStringsTest < ActionDispatch::IntegrationTest
  ENGLISH_CHROME = /The archive|Search articles|No articles found|Recently published|Across the rooms|Subscribe by feed|End of colophon|Previous videos|The screening room|You might also like|translation missing/i

  test "every site string exists in both languages" do
    keys = ->(hash, prefix = nil) {
      hash.flat_map do |k, v|
        path = [ prefix, k ].compact.join(".")
        # count: {one:, other:} is one string, not two keys
        v.is_a?(Hash) && !(v.keys - %i[zero one two few many other]).empty? ? keys.call(v, path) : [ path ]
      end
    }
    assert_equal keys.call(I18n.t("site", locale: :en)).sort, keys.call(I18n.t("site", locale: :ja)).sort
  end

  test "Japanese pages carry no English chrome" do
    [ "/ja", "/ja/articles", "/ja/about", "/ja/colophon", "/ja/videos", "/ja/articles/#{articles(:article_published_tech).slug}" ].each do |path|
      get path
      assert_response :success, path
      assert_no_match ENGLISH_CHROME, response.body, path
    end
  end

  test "the article list is labelled in Japanese" do
    get "/ja/articles"
    assert_select "input[name=search][placeholder=?]", "記事を検索"
    assert_select "input[type=submit][value=?]", "検索"
    assert_includes response.body, "アーカイブ"
  end

  test "English pages keep their English copy" do
    get "/en/articles"
    assert_select "input[name=search][placeholder=?]", "Search articles"
    assert_includes response.body, "The archive"

    get "/en/colophon"
    assert_includes response.body, "Subscribe by feed"
  end

  test "dates follow the page language" do
    article = articles(:article_published_tech)
    get "/ja/articles/#{article.slug}"
    assert_includes response.body, I18n.l(article.published_at.to_date, format: :eyebrow, locale: :ja)

    get "/en/articles/#{article.slug}"
    assert_includes response.body, article.published_at.strftime("%b %-d, %Y")
  end
end
