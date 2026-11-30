require "test_helper"

class WwwRedirectTest < ActionDispatch::IntegrationTest
  setup do
    @application_host = ENV["APPLICATION_HOST"]
    ENV["APPLICATION_HOST"] = "example.com"
  end

  teardown { ENV["APPLICATION_HOST"] = @application_host }

  test "www redirects permanently to the apex, keeping path and query" do
    host! "www.example.com"
    get "/en/privacy?ref=x"
    assert_response :moved_permanently
    assert_equal "http://example.com/en/privacy?ref=x", response.location
  end

  test "www redirects the root and non-GET requests too" do
    host! "WWW.example.com"
    get "/"
    assert_equal "http://example.com/", response.location
    post "/session"
    assert_response :moved_permanently
  end

  test "the apex and other hosts are served as usual" do
    %w[example.com wwwx.example.com www.other.example].each do |host|
      host! host
      get "/en/privacy"
      assert_response :success, host
    end
  end

  test "nothing is redirected when APPLICATION_HOST is not set" do
    ENV["APPLICATION_HOST"] = nil
    host! "www.example.com"
    get "/en/privacy"
    assert_response :success
  end
end
