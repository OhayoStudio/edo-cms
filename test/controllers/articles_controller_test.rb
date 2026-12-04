require "test_helper"

class ArticlesControllerTest < ActionDispatch::IntegrationTest
  fixtures :articles, :authors, :categories, :tags, :stories

  setup do
    @article = articles(:article_published_tech) # featured, published
    @draft   = articles(:article_draft_lifestyle) # draft
  end

  test "should get index and assign instance variables" do
    get articles_url
    assert_response :success
    assert_not_nil assigns(:articles), "@articles should be assigned"
    assert_not_nil assigns(:categories), "@categories should be assigned"
    assert_not_nil assigns(:authors), "@authors should be assigned"
  end

  test "index lists only published articles" do
    get articles_url
    assert_response :success
    assert_includes assigns(:articles), @article
    assert_not_includes assigns(:articles), @draft, "Drafts should not appear on the index"
  end

  test "index featured filter returns only featured articles" do
    get articles_url, params: { featured: "true" }
    assert_response :success
    assigns(:articles).each do |article|
      assert article.featured?, "Expected only featured articles with the featured filter"
    end
    assert_includes assigns(:articles), @article
  end

  test "index category_id filter returns only matching articles" do
    category = @article.category
    get articles_url, params: { category_id: category.id }
    assert_response :success
    assigns(:articles).each do |article|
      assert_equal category.id, article.category_id
    end
  end

  test "index author_id filter returns only matching articles" do
    author = @article.author
    get articles_url, params: { author_id: author.id }
    assert_response :success
    assigns(:articles).each do |article|
      assert_equal author.id, article.author_id
    end
  end

  test "index search filter matches on title" do
    get articles_url, params: { search: "Ruby on Rails 7" }
    assert_response :success
    assert_includes assigns(:articles), @article,
                    "Search should include the article whose title matches"
    assert_not_includes assigns(:articles), @draft,
                        "Search should exclude non-matching articles"
  end

  test "should show a published article by id and assign it" do
    get article_url(id: @article.id)
    assert_response :success
    assert_equal @article, assigns(:article), "@article should be assigned correctly"
  end

  test "should show a published article by its FriendlyId slug" do
    get article_url(id: @article.slug)
    assert_response :success
    assert_equal @article, assigns(:article), "Should find the article by slug"
  end

  test "a non-published article is not found" do
    get article_url(id: @draft.slug)
    assert_response :not_found
  end

  test "the index is titled with the Articles nav label" do
    get articles_url(locale: :ja)
    assert_select "h1", text: "記事"
    assert_select "title", /\| 記事\z/
  end

  test "the index title follows a Settings override of the nav label" do
    Setting.instance.update!(translation_overrides: { "en" => { "nav.primary.articles" => "Journal" } })
    get articles_url(locale: :en)
    assert_select "h1", text: "Journal"
    assert_select "title", /\| Journal\z/
  end

  # ── Article language ──

  def create_article(language:, slug:, title: "An article in some language")
    Article.create!(title: title, slug: slug, language: language, content: "<p>Body</p>",
                    author: @article.author, category: @article.category, status: :published, published_at: 1.hour.ago)
  end

  test "index lists the reader's language plus bilingual articles" do
    en = @article # language en (the default)
    ja = create_article(language: "ja", slug: "ja-only-article", title: "日本語だけの記事です")
    both = create_article(language: "ja_en", slug: "bilingual-article", title: "両方の言語 · Both")

    get articles_url(locale: :en)
    assert_includes assigns(:articles), en
    assert_not_includes assigns(:articles), ja
    assert_includes assigns(:articles), both

    get articles_url(locale: :ja)
    assert_includes assigns(:articles), ja
    assert_not_includes assigns(:articles), en
    assert_includes assigns(:articles), both

    get category_url(en.category, locale: :ja)
    assert_not_includes assigns(:articles), en
    assert_not_includes both.related_articles(locale: :en), ja
    assert_includes both.related_articles(locale: :ja), ja

    # The homepage stories and the RSS feed follow the same rule (Story.readable_in).
    [ ja, both ].each { |a| Story.find_or_create_by!(storyable: a) { |s| s.slug = a.slug; s.is_published = true; s.published_at = a.published_at } }
    assert_not_includes Story.readable_in(:en).where(storyable_type: "Article").pluck(:storyable_id), ja.id
    assert_includes Story.readable_in(:ja).where(storyable_type: "Article").pluck(:storyable_id), ja.id
  end

  test "an article still opens from either locale" do
    ja = create_article(language: "ja", slug: "ja-opens-anywhere", title: "どちらからでも開けます")
    get article_url(ja, locale: :en)
    assert_response :success
    get article_url(ja, locale: :ja)
    assert_response :success
  end

  test "the RSS feed lists the reader's language, keeps video stories, and says its language" do
    ja = create_article(language: "ja", slug: "ja-only-feed", title: "フィードの記事です")
    Story.create!(storyable: ja, slug: ja.slug, is_published: true, published_at: ja.published_at)
    video_story = stories(:story_for_video_intro_rails)

    get feed_url(locale: :en)
    assert_includes response.body, "<language>en</language>"
    assert_not_includes response.body, ja.slug
    assert_includes Story.readable_in(:en), video_story

    get feed_url(locale: :ja)
    assert_includes response.body, "<language>ja</language>"
    assert_includes response.body, ja.slug
    assert_includes Story.readable_in(:ja), video_story
  end

  test "a tag page links only the language versions that list something" do
    tag = tags(:tag_ruby)
    tag.articles = [ @article ] # English
    get tag_url(tag, locale: :en)
    assert_select "link[rel=alternate][hreflang]", count: 0

    @article.update!(language: "ja_en")
    get tag_url(tag, locale: :en)
    assert_select "link[rel=alternate][hreflang=ja]", count: 1
  end

  # The language tag and canonical URL follow the article's own language, not
  # the locale of the page it is served under (both serve the same body).
  def json_ld_article
    JSON.parse(css_select("script[type='application/ld+json']").map(&:text).find { |t| t.include?("NewsArticle") })
  end

  test "an English article is tagged en and canonical under /en, from either locale" do
    get article_url(@article, locale: :ja)
    assert_response :success
    assert_equal "en", json_ld_article["inLanguage"]
    assert_select "link[rel=canonical][href=?]", article_url(@article, locale: :en)
    assert_select "meta[property='og:url'][content=?]", article_url(@article, locale: :en)
    assert_select "meta[property='og:locale'][content=?]", "en_US"
    assert_select "link[rel=alternate][hreflang]", count: 0
  end

  test "a Japanese article is canonical under /ja" do
    @article.update!(language: "ja")
    get article_url(@article, locale: :en)
    assert_equal "ja", json_ld_article["inLanguage"]
    assert_select "link[rel=canonical][href=?]", article_url(@article, locale: :ja)
    assert_select "meta[property='og:locale'][content=?]", "ja_JP"
  end

  test "a Japanese article with an English version lists both languages, Japanese first" do
    @article.update!(language: "ja_en")
    get article_url(@article, locale: :en)
    assert_equal %w[ja en], json_ld_article["inLanguage"]
    assert_select "link[rel=canonical][href=?]", article_url(@article, locale: :ja)
  end

  test "the homepage lists the reader's language plus bilingual articles" do
    Video.find_each do |video|
      next if video.featured_image.attached?
      video.featured_image.attach(io: file_fixture("logo-wide.png").open, filename: "thumb.png", content_type: "image/png")
    end
    ja = create_article(language: "ja", slug: "ja-on-the-homepage", title: "トップページの記事です")
    both = create_article(language: "ja_en", slug: "both-on-the-homepage", title: "両方 · Both on the homepage")
    [ ja, both ].each { |a| Story.create!(storyable: a, slug: a.slug, is_published: true, published_at: a.published_at) }

    homepage_articles = -> { ([ assigns(:top_story) ] + assigns(:recent_stories) + assigns(:latest_stories_by_category)).compact.map(&:storyable) }

    get root_url(locale: :en)
    assert_response :success
    assert_not_includes homepage_articles.call, ja
    assert_includes homepage_articles.call, both

    get root_url(locale: :ja)
    assert_includes homepage_articles.call, ja
    assert_includes homepage_articles.call, both
    assert_not_includes homepage_articles.call, @article
    assert_operator assigns(:recent_stories).size, :<=, 6
  end

  test "the RSS feed body follows the reader's language" do
    ja = create_article(language: "ja", slug: "ja-feed-body", title: "フィード本文の記事です")
    both = create_article(language: "ja_en", slug: "both-feed-body", title: "両方 · Both in the feed")
    [ ja, both ].each { |a| Story.create!(storyable: a, slug: a.slug, is_published: true, published_at: a.published_at) }

    get feed_url(locale: :en)
    assert_not_includes response.body, ja.slug
    assert_includes response.body, both.slug
    assert_includes response.body, @article.slug

    get feed_url(locale: :ja)
    assert_includes response.body, ja.slug
    assert_includes response.body, both.slug
    assert_not_includes response.body, @article.slug
  end

  test "the JSON-LD url and main entity are the canonical page" do
    @article.update!(language: "ja")
    get article_url(@article, locale: :en)
    assert_equal article_url(@article, locale: :ja), json_ld_article["url"]
    assert_equal article_url(@article, locale: :ja), json_ld_article.dig("mainEntityOfPage", "@id")
  end

  test "an article in another language than the page says so; a bilingual one doesn't" do
    @article.update!(language: "ja")
    get article_url(@article, locale: :en)
    assert_select "h1[lang=ja]", text: @article.title
    assert_select ".article-body[lang=ja]"

    get article_url(@article, locale: :ja)
    assert_select "h1[lang]", count: 0

    @article.update!(language: "ja_en")
    get article_url(@article, locale: :en)
    assert_select ".article-body[lang]", count: 0
  end

  test "a category page links only the language versions that list something" do
    get category_url(@article.category, locale: :en)
    assert_select "link[rel=alternate][hreflang=ja]", count: 0
    @article.update!(language: "ja_en")
    get category_url(@article.category, locale: :en)
    assert_select "link[rel=alternate][hreflang=ja]", count: 1
  end
end
