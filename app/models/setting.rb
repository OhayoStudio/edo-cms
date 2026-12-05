class Setting < ApplicationRecord
  has_one_attached :logo_light
  has_one_attached :logo_dark
  has_one_attached :favicon
  has_one_attached :og_default_image

  store_accessor :nav_items,    :primary, :footer
  store_accessor :social_links, :twitter, :instagram, :github, :mastodon, :rss
  store_accessor :theme_colors,
    :primary, :primary_dark, :secondary, :accent, :background, :text_primary, :text

  # Default calm-morning palette — sage / ink / peach / cream / rule.
  # Editors can override any of these via Settings → Theme colors.
  THEME_DEFAULTS = {
    "primary"      => "#6e8c75",   # sage-deep — headings, CTAs
    "primary_dark" => "#4a4239",   # ink-soft — hover state
    "secondary"    => "#d9a17f",   # peach-deep — secondary accent
    "accent"       => "#e6dccb",   # rule — borders, dividers
    "background"   => "#f5ede0",   # cream — page background
    "text_primary" => "#6e8c75",   # sage-deep — primary text color
    "text"         => "#2b2620"    # ink — body text
  }.freeze

  # i18n keys editors can override from /admin/settings → Translations.
  # Anything outside this list is silently dropped by the writer below.
  # Extend in your fork to expose more keys (e.g. landing-page eyebrows)
  # — but keep `_html` keys and large copy blocks OUT; editors typing
  # raw markup is a footgun, and the form scales poorly past ~30 rows.
  EDITABLE_TRANSLATION_KEYS = %w[
    nav.primary.stories
    nav.primary.articles
    nav.primary.videos
    nav.primary.categories
    nav.primary.tags
    nav.primary.about
    nav.primary.colophon
    nav.footer.rss
    site.tagline
    site.meta_description
    banner.message
    banner.cta
  ].freeze

  CACHE_KEY = "setting/instance"

  def self.instance
    Rails.cache.fetch(instance_cache_key) { first_or_create! }
  end

  # The cache (Solid Cache in production) survives deploys, so a plain key
  # would keep serving a Setting marshaled before a migration added a column
  # — reading the new attribute then raises MissingAttributeError. Suffixing
  # a fingerprint of the table's columns makes any schema change start from
  # a fresh entry (the stale one just expires).
  def self.instance_cache_key(cols = columns)
    "#{CACHE_KEY}/#{Digest::MD5.hexdigest(cols.map { |c| "#{c.name}:#{c.sql_type}" }.join(','))}"
  end

  after_save  { Rails.cache.delete(self.class.instance_cache_key) }
  after_touch { Rails.cache.delete(self.class.instance_cache_key) }

  # Colors are written into a <style> tag on every page, the admin's included,
  # so only characters a CSS color needs are accepted: nothing that could
  # close the declaration or the tag. A stored value that doesn't fit falls
  # back to the default instead of reaching the page.
  COLOR_FORMAT = /\A[#a-zA-Z0-9(),.%\/ \-]{1,64}\z/

  validate :theme_colors_are_safe

  def theme_color(name)
    value = theme_colors.presence&.dig(name.to_s).to_s
    value.match?(COLOR_FORMAT) ? value : THEME_DEFAULTS[name.to_s]
  end

  # The site-wide announcement banner shows only when an admin flips it on.
  # The message/CTA copy comes from i18n (banner.message / banner.cta), which
  # always has a YAML fallback, so the toggle alone gates visibility. The CTA
  # link renders only when a URL is set (see common/_announcement_banner).
  def banner_visible?
    banner_enabled?
  end

  # Nav items are stored as arrays of *registry keys* (strings). The
  # renderer (SettingsHelper#nav_registry) maps each key to a translated
  # label + locale-aware path, so editors don't worry about i18n or URL
  # prefixing. Filters non-string entries so any leftover hashes from
  # the previous {label, path} format are silently ignored.
  def primary_nav_keys
    Array(nav_items["primary"]).filter_map { |item| item.is_a?(String) ? item : nil }
  end

  def footer_nav_keys
    Array(nav_items["footer"]).filter_map { |item| item.is_a?(String) ? item : nil }
  end

  # Reader used by Setting::OverridesBackend AND the admin form. Defaults
  # to an empty hash so callers never have to nil-check.
  def translation_overrides
    self[:translation_overrides] || {}
  end

  # Drop anything not in the whitelist and any blank values so the JSON
  # column stays clean. Called from the admin controller.
  def translation_overrides=(value)
    cleaned = (value || {}).each_with_object({}) do |(locale, keys), acc|
      locale_str = locale.to_s
      next unless I18n.available_locales.map(&:to_s).include?(locale_str)

      filtered = (keys || {}).each_with_object({}) do |(k, v), inner|
        next unless EDITABLE_TRANSLATION_KEYS.include?(k.to_s)
        next if v.to_s.strip.blank?
        inner[k.to_s] = v.to_s.strip
      end
      acc[locale_str] = filtered if filtered.any?
    end
    self[:translation_overrides] = cleaned
  end

  private

  def theme_colors_are_safe
    (theme_colors.presence || {}).each do |name, value|
      errors.add(:theme_colors, :invalid_color, name: name) if value.present? && !value.to_s.match?(COLOR_FORMAT)
    end
  end
end
