require "test_helper"

# The site description and tagline: a per-language text from
# Settings → Translations wins, then the all-language Settings field,
# then config/locales, then (description only) the site name.
class SiteMetaTest < ActionDispatch::IntegrationTest
  setup do
    @setting = Setting.instance
    @setting.update!(meta_description: nil, tagline: nil, translation_overrides: {})
  end

  test "with nothing set, the description is the site name and there is no tagline" do
    get root_path(locale: :ja)
    assert_select "meta[name=description][content=?]", @setting.site_name.presence || "My CMS"
    assert_select "h1.sr-only", text: (@setting.site_name.presence || "My CMS")
  end

  test "the Settings fields apply to every language" do
    @setting.update!(meta_description: "A description from settings.", tagline: "A tagline from settings.")

    %i[en ja].each do |locale|
      get root_path(locale: locale)
      assert_select "meta[name=description][content=?]", "A description from settings."
      assert_select "footer", text: /A tagline from settings\./
    end
  end

  test "a per-language text wins for its language only" do
    @setting.update!(
      meta_description: "Shared description.", tagline: "Shared tagline.",
      translation_overrides: { "ja" => { "site.meta_description" => "日本語の説明。", "site.tagline" => "日本語のタグライン。" } }
    )

    get root_path(locale: :ja)
    assert_select "meta[name=description][content=?]", "日本語の説明。"
    assert_select "footer", text: /日本語のタグライン。/

    get about_path(locale: :ja)
    assert_includes response.body, "日本語のタグライン。"

    get root_path(locale: :en)
    assert_select "meta[name=description][content=?]", "Shared description."
    assert_select "footer", text: /Shared tagline\./
  end

  test "the per-language keys can be saved from Settings" do
    @setting.update!(translation_overrides: { "en" => { "site.tagline" => "Kept.", "site.unknown" => "Dropped." } })
    assert_equal({ "en" => { "site.tagline" => "Kept." } }, @setting.reload.translation_overrides)
  end
end
