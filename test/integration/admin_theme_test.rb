require "test_helper"

# The admin wears the colors chosen in Admin → Settings, like the public pages.
class AdminThemeTest < ActionDispatch::IntegrationTest
  setup do
    post session_path, params: { email_address: users(:one).email_address, password: "password" }
  end

  test "colors saved in the settings reach the admin's head" do
    patch admin_setting_path, params: { setting: { theme_colors: { primary: "#123456", primary_dark: "rgb(1 2 3 / 90%)" } } }
    assert_response :redirect
    get admin_articles_path(locale: :en)
    assert_response :success
    assert_select "head style[data-turbo-track=reload]", text: /--cms-primary: #123456;/
    assert_select "head style", text: /--cms-primary-dark: rgb\(1 2 3 \/ 90%\);/
    assert_select "head style", text: /--cms-background: #{Regexp.escape(Setting::THEME_DEFAULTS["background"])};/
  end

  test "a value that could break out of the style tag is refused" do
    patch admin_setting_path, params: { setting: { theme_colors: { primary: "red; } </style><script>alert(1)</script>" } } }
    assert_response :unprocessable_entity
    assert_equal Setting::THEME_DEFAULTS["primary"], Setting.instance.theme_color(:primary)
  end

  test "an unsafe value already stored falls back to the default on every page" do
    Setting.instance.update_columns(theme_colors: { "primary" => "</style><script>alert(1)</script>" })
    Rails.cache.clear
    assert_equal Setting::THEME_DEFAULTS["primary"], Setting.instance.theme_color(:primary)

    get admin_articles_path(locale: :en)
    assert_response :success
    assert_select "script", text: /alert\(1\)/, count: 0
    get root_path(locale: :en)
    assert_select "script", text: /alert\(1\)/, count: 0
  end
end
