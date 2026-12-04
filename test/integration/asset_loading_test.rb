require "test_helper"

# Public pages skip the admin's rich-text editor and the Noto Sans JP stylesheet;
# the admin still gets the editor.
class AssetLoadingTest < ActionDispatch::IntegrationTest
  setup do
    # The homepage's video block needs a featured image on each shown video.
    Video.find_each do |video|
      next if video.featured_image.attached?
      video.featured_image.attach(io: file_fixture("logo-wide.png").open, filename: "thumb.png", content_type: "image/png")
    end
  end

  test "public pages load neither the editor nor the Japanese web font" do
    article = articles(:article_published_tech)
    [ root_path(locale: :en), root_path(locale: :ja), article_path(article, locale: :en), new_session_path ].each do |path|
      get path
      assert_response :success
      %w[lexxy activestorage admin].each do |name|
        assert_select "link[rel=modulepreload][href*='/#{name}-'], link[rel=modulepreload][href*='/#{name}.']", count: 0
      end
      assert_select "script[type=module]", text: /import "application"/
      # Content styles and the variables they read, not lexxy.css (which pulls in the editor's), tracked for Turbo.
      assert_select "link[rel=stylesheet][href*='/lexxy-']", count: 2
      assert_select "link[rel=stylesheet][href*='/lexxy-variables'][data-turbo-track=reload]", count: 1
      assert_select "link[rel=stylesheet][href*='/lexxy-content'][data-turbo-track=reload]", count: 1
      assert_select "link[href*='Noto+Sans+JP']", count: 0
      assert_select "link[href*='fonts.googleapis.com/css2'][href*='Plus+Jakarta+Sans:wght@400;']", count: 1
    end
  end

  test "admin pages load the editor" do
    post session_path, params: { email_address: users(:one).email_address, password: "password" }
    get admin_articles_path
    assert_response :success
    %w[lexxy activestorage.esm admin].each do |name|
      assert_select "link[rel=modulepreload][href*='/#{name}-']", minimum: 1
    end
    assert_select "script[type=module]", text: /import "admin"/
    assert_select "link[rel=stylesheet][href*='/lexxy-'][data-turbo-track=reload]", count: 1
    assert_select "link[rel=stylesheet][href*='/lexxy-content'], link[rel=stylesheet][href*='/lexxy-variables']", count: 0
  end

  test "signing in and out leave Turbo out (they cross layouts)" do
    get new_session_path
    assert_select "form[action*='/session'][data-turbo=false]", count: 1
    post session_path, params: { email_address: users(:one).email_address, password: "password" }
    get admin_articles_path
    assert_select "form[action*='/session'][data-turbo=false] input[name=_method][value=delete]", count: 1
  end
end
