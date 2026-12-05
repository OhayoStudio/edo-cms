# app/models/tag.rb
class Tag < ApplicationRecord
  extend FriendlyId
  friendly_id :name, use: [ :slugged, :history ]

  paginates_per 10
  max_paginates_per 10

  # Relationships
  has_and_belongs_to_many :articles

  # Validations
  # Case-insensitive, like the keyword lookup: "Hiking" and "hiking" are one tag.
  validates :name, presence: true, uniqueness: { case_sensitive: false }
  validates :slug, presence: true, uniqueness: true
  validate :slug_has_a_letter
  validate :slug_not_in_another_tags_history
  # validates :meta_title, length: { maximum: 60 }
  # validates :meta_description, length: { maximum: 160 }

  # Callbacks
  before_validation :generate_slug

  # The tag with this name, or with the slug the name would get (current or
  # former), so "Travel" and "travel" are one tag. A name that gives no slug
  # with a letter matches by name only (a slug of digits would be read as an id).
  def self.find_by_name_or_slug(name)
    find_by("LOWER(name) = ?", name.to_s.downcase) || begin
      slug = name.to_s.parameterize
      friendly.find(slug) if slug.match?(/[a-z]/)
    rescue ActiveRecord::RecordNotFound
      nil
    end
  end

  # Scopes
  scope :featured, -> { where(featured: true) }
  scope :not_deleted, -> { where(deleted_at: nil) }
  scope :with_articles, -> { joins(:articles).distinct }

  # Methods
  def article_count
    articles.published.count
  end

  private

  # generate_slug below owns the slug. FriendlyId's own fallback would give
  # a Japanese name a random UUID instead of asking for a slug.
  def should_generate_new_friendly_id?
    false
  end

  # A former slug still answers for its tag (TagsController redirects it), so
  # another tag can't take it. A tag may return to one of its own.
  def slug_not_in_another_tags_history
    return if slug.blank? || errors.of_kind?(:slug, :taken) # the uniqueness check said so already

    taken = FriendlyId::Slug.where(sluggable_type: "Tag", slug: slug)
    taken = taken.where.not(sluggable_id: id) if persisted?
    errors.add(:slug, :taken) if taken.exists?
  end

  # A slug of digits alone reads as a record id in URLs and admin links.
  def slug_has_a_letter
    errors.add(:slug, :needs_a_letter) if slug.present? && slug !~ /[a-z]/
  end

  # The slug is the tag's URL, so it is set once and then kept: renaming a
  # tag no longer moves its page. An explicit slug from the admin is
  # normalized; a blank one is derived from the name. A Japanese name
  # transliterates to nothing (or to its digits alone), so such a tag
  # needs its slug typed in.
  def generate_slug
    self.slug = (slug.present? ? slug : name).to_s.parameterize.presence
  end
end
