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

  test "icon.ico holds a 16px and a 32px frame, both with the mark" do
    frames = icon("icon.ico").pages
    assert_equal [ [ 16, 16 ], [ 32, 32 ] ], frames.map(&:dimensions)
    assert mark_drawn?(frames.last), "the 32px frame is a blank tile"
    # Too small for the cream to survive anti-aliasing; it must still not be flat.
    assert_operator frames.first.get_pixels[8].map { |px| px.first(3) }.uniq.size, :>, 2, "the 16px frame is a blank tile"
  end

  test "the iOS and maskable icons fill the whole square" do
    %w[icon-maskable.png icon-apple-touch.png].each do |name|
      assert opaque?(icon(name)), "#{name} has transparent corners"
    end
    assert_not opaque?(icon("icon.png")), "icon.png keeps its rounded corners"
  end

  # [rel, href] of every icon link on the page just requested.
  def icon_links
    assert_response :success
    css_select("link[rel=icon], link[rel=apple-touch-icon]").map { |l| [ l["rel"], l["href"] ] }
  end

  def manifest_icons
    get pwa_manifest_path(format: :json)
    assert_response :success
    JSON.parse(response.body)["icons"]
  end

  def sign_in
    post session_path, params: { email_address: users(:one).email_address, password: "password" }
  end

  PLACEHOLDER_LINKS = [ %w[icon /icon.png], %w[icon /icon.svg], %w[apple-touch-icon /icon-apple-touch.png] ].freeze

  test "the public layout links the placeholder icons, each to a file that exists" do
    get root_path(locale: :en)

    assert_equal PLACEHOLDER_LINKS, icon_links
    PLACEHOLDER_LINKS.each { |_rel, href| assert Rails.public_path.join(href.delete_prefix("/")).exist?, href }
  end

  test "the admin layout links the same placeholder icons" do
    sign_in
    get admin_root_path

    assert_equal PLACEHOLDER_LINKS, icon_links
  end

  test "the manifest offers the full-square icon as maskable" do
    assert_equal [
      { "src" => "/icon.png", "type" => "image/png", "sizes" => "512x512" },
      { "src" => "/icon-maskable.png", "type" => "image/png", "sizes" => "512x512", "purpose" => "maskable" }
    ], manifest_icons
  end

  test "an uploaded favicon replaces every placeholder, with its own type" do
    @setting.favicon.attach(io: Rails.public_path.join("icon.svg").open, filename: "favicon.svg", content_type: "image/svg+xml")
    sign_in

    [ root_path(locale: :en), admin_root_path ].each do |path|
      get path
      links = icon_links
      assert_equal %w[icon apple-touch-icon], links.map(&:first), path
      links.each { |_rel, href| assert_includes href, "/rails/active_storage/blobs/", path }
    end

    icons = manifest_icons
    assert_equal [ nil, "maskable" ], icons.map { |i| i["purpose"] }
    icons.each do |i|
      assert_includes i["src"], "/rails/active_storage/blobs/"
      assert_equal "image/svg+xml", i["type"]
    end
  end
end
