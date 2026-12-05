require "test_helper"

# The admin wears the colors chosen in Admin → Settings, like the public pages.
class AdminThemeTest < ActionDispatch::IntegrationTest
  test "the admin layout carries the colors chosen in the settings" do
    Setting.instance.update!(theme_colors: { "primary" => "#123456" })
    post session_path, params: { email_address: users(:one).email_address, password: "password" }
    get admin_articles_path(locale: :en)
    assert_response :success
    assert_select "style", text: /--cms-primary: #123456;/
  end
end
