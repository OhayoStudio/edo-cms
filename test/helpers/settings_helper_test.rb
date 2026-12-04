require "test_helper"

class SettingsHelperTest < ActionView::TestCase
  setup do
    @setting = Setting.instance
  end

  def set_social(links)
    @setting.update!(social_links: links)
    @_cms_setting = nil # bust the helper's per-request memoization
  end

  test "skips blank and missing values" do
    set_social("twitter" => "ohayo", "instagram" => "", "github" => nil)

    keys = social_links.map { |l| l[:key] }
    assert_equal [ :twitter ], keys
  end

  test "expands a bare handle against the service base url" do
    set_social("twitter" => "ohayo")

    link = social_links.find { |l| l[:key] == :twitter }
    assert_equal "https://x.com/ohayo", link[:url]
    assert_equal "X / Twitter", link[:label]
  end

  test "strips a leading @ from handles" do
    set_social("instagram" => "@ohayo")

    link = social_links.find { |l| l[:key] == :instagram }
    assert_equal "https://instagram.com/ohayo", link[:url]
  end

  test "passes a full url through untouched" do
    set_social("github" => "https://github.com/OhayoStudio")

    link = social_links.find { |l| l[:key] == :github }
    assert_equal "https://github.com/OhayoStudio", link[:url]
  end

  test "rss resolves to the local feed path" do
    set_social("rss" => "on")

    link = social_links.find { |l| l[:key] == :rss }
    assert_equal feed_path(format: :rss), link[:url]
  end

  test "preserves service display order" do
    set_social("rss" => "on", "twitter" => "ohayo", "github" => "OhayoStudio")

    assert_equal [ :twitter, :github, :rss ], social_links.map { |l| l[:key] }
  end

  # The variant cms_logo_tag links to, decoded from its src.
  def logo_variant_from(html)
    src = html[/src="([^"]+)"/, 1]
    assert_includes src, "/rails/active_storage/representations/"
    variation_key = src.split("/")[-2]
    @setting.logo_light.variant(ActiveStorage::Variation.decode(variation_key).transformations)
  end

  test "cms_logo_tag limits a raster logo to 192px tall as WebP, keeping its proportions" do
    @setting.logo_light.attach(io: file_fixture("logo-tall.png").open, filename: "logo.png", content_type: "image/png")
    html = cms_logo_tag(@setting.logo_light, alt: "Logo", class: "h-16")
    assert_includes html, 'alt="Logo"'

    image = MiniMagick::Image.read(logo_variant_from(html).processed.download)
    assert_equal "WEBP", image.type
    assert_equal [ 480, 192 ], image.dimensions # 1000x400 scaled by height only
  end

  test "cms_logo_tag never upscales or narrows a short wide logo" do
    @setting.logo_light.attach(io: file_fixture("logo-wide.png").open, filename: "logo.png", content_type: "image/png")
    image = MiniMagick::Image.read(logo_variant_from(cms_logo_tag(@setting.logo_light, alt: "Logo")).processed.download)
    assert_equal [ 600, 120 ], image.dimensions
  end

  test "cms_logo_tag serves an SVG logo as uploaded" do
    @setting.logo_light.attach(io: File.open(Rails.root.join("public/icon.svg")), filename: "logo.svg", content_type: "image/svg+xml")
    html = cms_logo_tag(@setting.logo_light, alt: "Logo")
    assert_includes html, "/rails/active_storage/blobs/"
    assert_not_includes html, "/representations/"
  end
end
