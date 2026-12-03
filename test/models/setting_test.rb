require "test_helper"

class SettingTest < ActiveSupport::TestCase
  setup do
    @original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
  end

  teardown do
    Rails.cache = @original_cache
  end

  test "instance cache key changes when the table's columns change" do
    key = Setting.instance_cache_key
    assert key.start_with?("#{Setting::CACHE_KEY}/")

    fewer_columns = Setting.columns.reject { |c| c.name == "tagline" }
    assert_not_equal key, Setting.instance_cache_key(fewer_columns)
  end

  test "an entry cached under an older schema is not served" do
    Rails.cache.write(Setting.instance_cache_key(Setting.columns.first(3)), :stale)
    Rails.cache.write(Setting::CACHE_KEY, :stale)

    assert_kind_of Setting, Setting.instance
  end

  test "saving invalidates the cached instance" do
    Setting.instance
    assert Rails.cache.exist?(Setting.instance_cache_key)

    Setting.first.update!(tagline: "changed")
    assert_not Rails.cache.exist?(Setting.instance_cache_key)
  end

  test "touching invalidates the cached instance" do
    Setting.instance
    Setting.first.touch
    assert_not Rails.cache.exist?(Setting.instance_cache_key)
  end
end
