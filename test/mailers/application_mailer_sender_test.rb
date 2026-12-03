require "test_helper"

class ApplicationMailerSenderTest < ActionMailer::TestCase
  def sender = PasswordsMailer.reset(users(:one)).from

  test "MAILER_FROM wins" do
    Setting.instance.update!(contact_email: "contact@site.test")
    with_env("MAILER_FROM" => "noreply@site.test") { assert_equal [ "noreply@site.test" ], sender }
  end

  test "else the contact email from Settings" do
    Setting.instance.update!(contact_email: "contact@site.test")
    with_env("MAILER_FROM" => nil) { assert_equal [ "contact@site.test" ], sender }
  end

  private

  def with_env(vars)
    old = vars.keys.to_h { |k| [ k, ENV[k] ] }
    vars.each { |k, v| ENV[k] = v }
    yield
  ensure
    old.each { |k, v| ENV[k] = v }
  end
end
