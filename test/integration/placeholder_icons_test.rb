require "test_helper"

# The placeholder icons in public/, shown until a favicon is uploaded in
# /admin/settings. bin/icons builds the PNG and ICO files from icon.svg.
class PlaceholderIconsTest < ActionDispatch::IntegrationTest
  setup do
    @setting = Setting.instance
    @setting.favicon.purge if @setting.favicon.attached?
  end

  def icon(name) = MiniMagick::Image.open(Rails.public_path.join(name).to_s)

  def opaque?(image) = image["%[opaque]"].casecmp?("true")

  # A render that lost the "edo" mark is one flat colour (plus the
  # anti-aliased corners); the mark adds its own cream colour.
  def mark_drawn?(image)
    w, h = image.dimensions
    row = image.get_pixels[h / 2]
    row.map { |px| px.first(3) }.uniq.size > 2 && row.any? { |r, g, b| r > 200 && g > 200 && b > 180 }
  end

  test "icon.svg draws the mark as outlines, not as text that needs a font" do
    svg = Rails.public_path.join("icon.svg").read
    assert_no_match(/<text|font-family/, svg)
    assert_match(/<path/, svg)
  end

  test "the raster icons have their sizes and the mark" do
    { "icon.png" => 512, "icon-maskable.png" => 512, "icon-apple-touch.png" => 180 }.each do |name, size|
      image = icon(name)
      assert_equal [ size, size ], image.dimensions, name
      assert mark_drawn?(image), "#{name} is a blank tile"
    end
  end

  test "the iOS and maskable icons fill the whole square" do
    %w[icon-maskable.png icon-apple-touch.png].each do |name|
      assert opaque?(icon(name)), "#{name} has transparent corners"
    end
    assert_not opaque?(icon("icon.png")), "icon.png keeps its rounded corners"
  end

  test "layouts link the placeholder icons, each to a file that exists" do
    get root_path(locale: :en)

    hrefs = css_select("link[rel=icon], link[rel=apple-touch-icon]").map { |l| l["href"] }
    assert_equal %w[/icon.png /icon.svg /icon-apple-touch.png], hrefs
    hrefs.each { |href| assert Rails.public_path.join(href.delete_prefix("/")).exist?, href }
  end

  test "the manifest offers the full-square icon as maskable" do
    get pwa_manifest_path(format: :json)

    icons = JSON.parse(response.body)["icons"]
    assert_equal "/icon.png", icons.find { |i| i["purpose"].nil? }["src"]
    assert_equal "/icon-maskable.png", icons.find { |i| i["purpose"] == "maskable" }["src"]
  end

  test "an uploaded favicon replaces every placeholder" do
    @setting.favicon.attach(io: file_fixture("logo-wide.png").open, filename: "favicon.png", content_type: "image/png")

    get root_path(locale: :en)
    css_select("link[rel=icon], link[rel=apple-touch-icon]").each do |link|
      assert_includes link["href"], "/rails/active_storage/blobs/"
    end

    get pwa_manifest_path(format: :json)
    JSON.parse(response.body)["icons"].each do |i|
      assert_includes i["src"], "/rails/active_storage/blobs/"
    end
  end
end
