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

  test "a Japanese-only text doesn't leak into English when Settings is blank" do
    @setting.update!(translation_overrides: { "ja" => { "site.meta_description" => "日本語の説明。", "site.tagline" => "日本語のタグライン。" } })

    get root_path(locale: :ja)
    assert_select "meta[name=description][content=?]", "日本語の説明。"
    assert_select "footer", text: /日本語のタグライン。/

    get root_path(locale: :en)
    assert_select "meta[name=description][content=?]", @setting.site_name.presence || "My CMS"
    assert_select "footer", text: /日本語のタグライン。/, count: 0
  end

  test "a default in config/locales is used when Settings is blank, and the Settings field beats it" do
    with_locale_defaults(tagline: "Locale tagline.", meta_description: "Locale description.") do
      get root_path(locale: :en)
      assert_select "meta[name=description][content=?]", "Locale description."
      assert_select "footer", text: /Locale tagline\./

      @setting.update!(meta_description: "Settings description.", tagline: "Settings tagline.")
      get root_path(locale: :en)
      assert_select "meta[name=description][content=?]", "Settings description."
      assert_select "footer", text: /Settings tagline\./
    end
  end

  test "both per-language keys save from the Settings form" do
    post session_path, params: { email_address: users(:one).email_address, password: "password" }
    patch admin_setting_path, params: { setting: { translation_overrides: {
      "ja" => { "site.tagline" => "タグライン。", "site.meta_description" => "説明。", "site.unknown" => "Dropped." }
    } } }
    assert_response :redirect
    assert_equal({ "ja" => { "site.tagline" => "タグライン。", "site.meta_description" => "説明。" } },
                 @setting.reload.translation_overrides)
  end

  private

  # Put defaults in the YAML backend (behind the Settings overrides) for
  # the block, then put the template's blank ones back.
  def with_locale_defaults(**values)
    yaml = I18n.backend.backends.last
    # Load config/locales first. When this is the first test to touch I18n,
    # the lazy load would otherwise run after the store and overwrite it.
    yaml.available_locales
    yaml.store_translations(:en, site: values)
    yield
  ensure
    yaml.store_translations(:en, site: values.transform_values { "" })
  end
end
