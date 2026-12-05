class Article < ApplicationRecord
  extend FriendlyId
  friendly_id :title, use: :slugged

  paginates_per 10
  max_paginates_per 10

  # Active Storage and Action Text
  has_rich_text :content
  has_one_attached :featured_image do |attachable|
    attachable.variant :hero,  resize_to_limit: [ 1600, 900 ]
    attachable.variant :thumb, resize_to_limit: [ 600, 400 ]
    attachable.variant :og,    resize_to_limit: [ 1200, 630 ], format: :webp
  end

  # Relationships
  belongs_to :author
  belongs_to :category
  has_and_belongs_to_many :tags
  has_one :story, as: :storyable, dependent: :destroy

  # Enums
  enum :status, %i[draft review published archived]

  # The language(s) the body is written in, primary first. Every locale serves
  # the same body, so the page in the primary language is the canonical one.
  LANGUAGES = {
    "en"    => %w[en],
    "ja"    => %w[ja],
    "ja_en" => %w[ja en]
  }.freeze

  # Validations
  validates :language, inclusion: { in: LANGUAGES.keys }
  validates :title, presence: true, length: { minimum: 5, maximum: 200 }
  validates :slug, presence: true, uniqueness: true
  validates :meta_description, length: { maximum: 160 }
  validates :excerpt, length: { maximum: 400 }
  validates :content, presence: true
  validates :reading_time, numericality: { only_integer: true, greater_than: 0 }
  # validates :view_count, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :status, presence: true
  # `status` is a string-backed enum, so `status == :published` (symbol) was always
  # false and this guard never fired. Use the enum predicate so it actually validates.
  validates :published_at, presence: true, if: :published?
  # validates :featured_image, content_type: %i(png jpg jpeg), size: { less_than: 5.megabytes }

  # Callbacks
  before_validation :generate_slug
  # Before validation, not before save: the form says "auto-calculated on save", and an
  # empty field would otherwise fail the numericality check before it was ever filled.
  before_validation :calculate_reading_time
  after_initialize :set_default_status, if: :new_record?

  # Scopes
  scope :published, -> { where.not(published_at: nil).where(status: :published) }
  # Public listings: newest first, id breaking ties so pages stay stable.
  scope :newest_first, -> { order(published_at: :desc, id: :desc) }
  scope :featured, -> { where(featured: true) }
  # Articles a reader of `locale` can read: written in it, or bilingual (ja_en).
  scope :readable_in, ->(locale) { where(language: LANGUAGES.select { |_, locales| locales.include?(locale.to_s) }.keys) }

  def content_locales
    LANGUAGES.fetch(language, [ I18n.default_locale.to_s ])
  end

  def primary_locale
    content_locales.first.to_sym
  end

  # Related articles a reader of `locale` can read (see readable_in).
  def related_articles(limit = 3, locale: I18n.locale)
    Article.published.readable_in(locale)
           .where(category_id: category_id)
           .where.not(id: id)
           .order(published_at: :desc)
           .limit(limit)
  end

  def tag_related_articles(limit = 3, locale: I18n.locale)
    Article.published.readable_in(locale)
           .joins(:tags)
           .where(tags: { id: tags.pluck(:id) })
           .where.not(id: id)
           .distinct
           .order(published_at: :desc)
           .limit(limit)
  end
  #

  private

  def set_default_status
    self.status ||= :draft
  end

  def generate_slug
    self.slug = title.parameterize if title.present? && slug.blank?
  end

  def calculate_reading_time
    if content.present? && content.body.present? && content.body.to_plain_text.present?
      words_per_minute = 200
      word_count = content.to_plain_text.split.size
      self.reading_time = (word_count.to_f / words_per_minute).ceil
      self.reading_time = 1 if self.reading_time < 1 # Ensure it's at least 1
    else
      self.reading_time = 1 # Default to 1 minute if no content or content is blank
    end
  end
end
