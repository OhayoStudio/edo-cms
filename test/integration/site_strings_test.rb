require "test_helper"

# The public pages around the content follow the page's language. Only what
# editors write (articles, categories, tags, videos) stays in the language it
# was written in.
class SiteStringsTest < ActionDispatch::IntegrationTest
  # Every English label the public views used to hard-code, plus English
  # month names (dates must go through l()).
  ENGLISH_CHROME = Regexp.union(
    /The archive|Search (articles|stories)|No articles found|Recently published|Across the rooms/,
    /Now showing|Featured|Motion pictures|All videos|Previous videos|The screening room|See more/,
    /You might also like|\d+ (stories|entries|pieces)\b|\d+ min( read)?\b/,
    /By post|One letter|Notify me|Enter your email|Otherwise|Latest stories/,
    /Subscribe by feed|Read it in your reader|Add to feed reader|End of colophon|Updated /,
    /\b(Jan(uary)?|Feb(ruary)?|Mar(ch)?|Apr(il)?|May|June?|July?|Aug(ust)?|Sep(t(ember)?)?|Oct(ober)?|Nov(ember)?|Dec(ember)?) \d/,
    /Main navigation|Mobile navigation|Footer navigation|Open menu|Toggle dark mode/,
    /translation missing/i
  )

  setup do
    Setting.instance.update!(
      tagline: "A tagline.", contact_email: "hello@example.com",
      newsletter_provider: "custom", newsletter_form_action: "https://example.com/subscribe"
    )

    # Two bilingual articles in one category, with images, so the Japanese
    # listings, homepage cards, related articles and About's footer render.
    @article = articles(:article_published_tech)
    @article.update!(language: "ja_en")
    # Newer than the extra videos, older than @second: the first recent story,
    # so the feature card (date, reading time) renders.
    @article.story.update!(published_at: 5.days.ago)
    @second = Article.create!(
      title: "A second bilingual article", content: "Body text.", language: "ja_en",
      author: @article.author, category: @article.category,
      status: :published, published_at: 1.day.ago
    )
    # The newest top story, so the homepage hero (date, reading time) renders.
    Story.create!(storyable: @second, slug: @second.slug, is_published: true, is_top: true, published_at: @second.published_at)
    [ @article, @second ].each { |a| a.featured_image.attach(io: file_fixture("logo-wide.png").open, filename: "cover.png") }

    # Four published videos, so /videos has its archive band too.
    2.times do |i|
      video = Video.create!(title: "Extra video #{i}", description: "A video.",
                            url: "https://www.youtube.com/watch?v=abcdefghij#{i}", use_youtube_thumbnail: "1")
      Story.create!(storyable: video, slug: video.slug, is_published: true, published_at: (10 + i).days.ago)
    end
  end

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
    expected = {
      "/ja"                          => [ "新着", "上映中", "注目", "分で読めます",
                                          I18n.l(@second.published_at.to_date, format: :long_day, locale: :ja),
                                          I18n.l(@article.published_at.to_date, format: :eyebrow, locale: :ja) ],
      "/ja/articles"                 => [ "アーカイブ", "記事を検索", "2件" ],
      "/ja/about"                    => [ "メールでお知らせ", "通知を受け取る", "そのほか", "最新の記事" ],
      "/ja/colophon"                 => [ "フィードで購読", "奥付ここまで", "更新" ],
      "/ja/videos"                   => [ "上映室", "これまでのビデオ", "4本" ],
      "/ja/tags"                     => [],
      "/ja/categories"               => [],
      "/ja/articles/#{@article.slug}" => [ "こちらもおすすめ", "年" ]
    }
    expected.each do |path, words|
      get path
      assert_response :success, path
      # The assertions below would pass vacuously if a section didn't render.
      words.each { |w| assert_includes response.body, w, "#{path} should show #{w}" }
      assert_no_match ENGLISH_CHROME, strip_content(response.body), path
    end
  end

  test "English pages keep their English copy" do
    get "/en/articles"
    assert_select "input[name=search][placeholder=?][aria-label=?]", "Search articles", "Search articles"
    assert_includes response.body, "The archive"

    get "/en/colophon"
    assert_includes response.body, "Subscribe by feed"

    get "/en/videos"
    assert_select "title", text: /\| Videos\z/
    assert_includes response.body, "Previous videos"
  end

  test "page titles use the nav labels, which Settings can override" do
    Setting.instance.update!(translation_overrides: { "ja" => { "nav.primary.videos" => "映像" } })
    get "/ja/videos"
    assert_select "title", text: /\| 映像\z/
    get "/ja/tags"
    assert_select "title", text: /\| タグ\z/
  end

  test "dates follow the page language" do
    get "/ja/articles/#{@article.slug}"
    assert_includes response.body, I18n.l(@article.published_at.to_date, format: :eyebrow, locale: :ja)

    get "/en/articles/#{@article.slug}"
    assert_includes response.body, @article.published_at.strftime("%b %-d, %Y")
  end

  test "the video description button is labelled in the page language" do
    get "/ja/videos"
    assert_select "[data-controller=description-expand][data-description-expand-more-label-value=?]", "もっと見る"
    assert_select "[data-controller=description-expand][data-description-expand-close-label-value=?]", "閉じる"
    assert_select "[data-description-expand-more-label-value='See more']", count: 0
    assert_select "[data-description-expand-close-label-value=Close]", count: 0
  end

  test "short button labels are in the page language" do
    # Too short to search for in the page text, so checked where they are.
    get "/ja/articles"
    assert_select "input[type=submit][value=?]", "検索"
    assert_select "input[type=submit][value=Go]", count: 0
    assert_select "aside div", text: "検索"
    assert_select "aside div", text: "Search", count: 0
  end

  private

  # Editor-written text (titles, descriptions, fixture copy) may be English
  # on a Japanese page; only the chrome must not be. Drop the obvious
  # content containers and the head's metadata before matching.
  def strip_content(html)
    doc = Nokogiri::HTML(html)
    # Labels that live in attributes, which doc.text leaves out.
    attributes = doc.css("input[placeholder], input[type=submit], [aria-label], [data-controller=description-expand]").flat_map do |node|
      node.attributes.values_at("placeholder", "value", "aria-label",
                                "data-description-expand-more-label-value", "data-description-expand-close-label-value")
          .compact.map(&:value)
    end
    doc.css("head, script, [data-controller=description-expand], .article-body, .lexxy-content").each(&:remove)
    [ doc.text, *attributes ].join("\n")
  end
end
