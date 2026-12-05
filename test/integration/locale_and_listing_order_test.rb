require "test_helper"

class LocaleAndListingOrderTest < ActionDispatch::IntegrationTest
  test "an unknown ?locale= neither picks the language nor replaces the reader's cookie" do
    cookies[:locale] = "ja"
    get "/articles?locale=fr"
    assert_response :success
    assert_select "html[lang=ja]"
    assert_equal "ja", cookies[:locale]
  end

  test "with no cookie, an unknown ?locale= follows the browser and sets no cookie" do
    get "/articles?locale=fr", headers: { "Accept-Language" => "ja" }
    assert_response :success
    assert_select "html[lang=ja]"
    assert_nil cookies[:locale]
  end

  test "a known ?locale= picks the language and is remembered" do
    cookies[:locale] = "ja"
    get "/articles?locale=en"
    assert_response :success
    assert_select "html[lang=en]"
    assert_equal "en", cookies[:locale]
  end

  test "category and tag listings show the newest articles first" do
    base = articles(:article_published_tech)
    tag = tags(:tag_ruby)
    # Created oldest last, so insertion order and date order disagree.
    dated = [ 1, 3, 2 ].map do |days|
      Article.create!(title: "Dated #{days}", content: "Body.", author: base.author, category: base.category,
                      language: base.language, status: :published, published_at: days.days.ago).tap { _1.tags << tag }
    end
    newest_first = dated.sort_by(&:published_at).reverse

    get "/en/categories/#{base.category.slug}"
    listed = assigns(:articles).to_a & dated
    assert_equal newest_first, listed

    get "/en/tags/#{tag.slug}"
    assert_equal newest_first, assigns(:articles).to_a
  end

  test "articles published at the same moment are ordered by id, on every listing" do
    base = articles(:article_published_tech)
    tag = tags(:tag_ruby)
    moment = 1.hour.ago.change(usec: 0)
    first, second = 2.times.map do |i|
      Article.create!(title: "Same moment #{i}", content: "Body.", author: base.author, category: base.category,
                      language: base.language, status: :published, published_at: moment).tap { _1.tags << tag }
    end
    assert_operator second.id, :>, first.id

    [ "/en/articles", "/en/categories/#{base.category.slug}", "/en/tags/#{tag.slug}" ].each do |path|
      get path
      assert_equal [ second, first ], assigns(:articles).to_a & [ first, second ], path
    end
  end
end
