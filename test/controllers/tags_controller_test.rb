require "test_helper"

class TagsControllerTest < ActionDispatch::IntegrationTest
  fixtures :tags, :articles, :authors, :categories

  setup do
    @tag = tags(:tag_ruby)
    @published_article = articles(:article_published_tech) # status: :published
    @draft_article = articles(:article_draft_lifestyle)    # status: :draft

    @tag.articles << @published_article unless @tag.articles.include?(@published_article)
    @tag.articles << @draft_article unless @tag.articles.include?(@draft_article)
  end

  test "should get index and assign tags" do
    get tags_url
    assert_response :success
    assert_not_nil assigns(:tags), "@tags should be assigned"
  end

  test "a numeric id redirects to the tag's slug" do
    get "/en/tags/#{@tag.id}"
    assert_response :moved_permanently
    assert_redirected_to "/en/tags/#{@tag.slug}"
  end

  test "should show tag, assign collections, and render articles/index" do
    get tag_url(id: @tag.slug)
    assert_response :success

    assert_equal @tag, assigns(:tag), "@tag should be assigned correctly"
    assert_not_nil assigns(:articles), "@articles should be assigned"
    assert_not_nil assigns(:tags), "All @tags should be assigned for the sidebar"
    assert_not_nil assigns(:categories), "All @categories should be assigned for the sidebar"
    assert_template "articles/index", "Should render the articles/index template"

    assert_includes assigns(:articles), @published_article
    assert_not_includes assigns(:articles), @draft_article,
                        "Only published articles should be listed for a tag"
  end

  test "an old slug redirects permanently to the current one" do
    tag = Tag.create!(name: "Slow travel")
    tag.update!(slug: "slow-travel-diary")
    get "/ja/tags/slow-travel"
    assert_response :moved_permanently
    assert_redirected_to "/ja/tags/slow-travel-diary"
  end

  test "a tag page names itself and declares its own canonical" do
    get "/en/tags/#{@tag.slug}"
    assert_response :success
    assert_select "title", /#{@tag.name}/
    assert_select "h1", /#{@tag.name}/
    assert_select "link[rel=canonical][href$='/en/tags/#{@tag.slug}']"
  end

  test "should show tag by its FriendlyId slug" do
    get tag_url(id: @tag.slug)
    assert_response :success
    assert_equal @tag, assigns(:tag), "Should find the tag by slug"
  end

  test "an old-slug redirect keeps the page and the URL's own locale" do
    tag = Tag.create!(name: "Slow travel")
    tag.update!(slug: "slow-travel-diary")

    get "/ja/tags/slow-travel?page=2"
    assert_redirected_to "/ja/tags/slow-travel-diary?page=2"

    # Unprefixed: no locale is written into the cached 301, whatever the cookie says.
    cookies[:locale] = "ja"
    get "/tags/slow-travel"
    assert_redirected_to "/tags/slow-travel-diary"
  end

  test "a redirect ignores an unknown locale or a nested page instead of failing" do
    get "/tags/#{@tag.id}?locale=fr"
    assert_redirected_to "/tags/#{@tag.slug}"

    get "/en/tags/#{@tag.id}?page[a]=1"
    assert_redirected_to "/en/tags/#{@tag.slug}"

    get "/en/tags/#{@tag.slug}?page[a]=1"
    assert_response :success
  end
end
