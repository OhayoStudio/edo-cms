class Story < ApplicationRecord
  belongs_to :storyable, polymorphic: true

  scope :published, -> { where(is_published: true) }
  scope :recent, -> { order(published_at: :desc) }
  scope :with_slug, -> { where.not(slug: nil) }
  scope :limit_3, -> { limit(3) }
  scope :limit_4, -> { limit(4) }
  scope :top, -> { where(is_top: true) }
  # Stories a reader of `locale` can read: every non-article story, and article stories
  # whose article is written in that language or is bilingual (Article.readable_in).
  scope :readable_in, ->(locale) {
    where.not(storyable_type: "Article")
         .or(where(storyable_type: "Article", storyable_id: Article.readable_in(locale).select(:id)))
  }

  def to_param
    slug
  end
end
