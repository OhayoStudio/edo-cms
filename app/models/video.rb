class Video < ApplicationRecord
    extend FriendlyId
    friendly_id :title, use: :slugged

    has_one_attached :featured_image do |attachable|
      attachable.variant :hero,  resize_to_limit: [ 1600, 900 ]
      attachable.variant :thumb, resize_to_limit: [ 600, 400 ]
      attachable.variant :og,    resize_to_limit: [ 1200, 630 ], format: :webp
    end
    has_one :story, as: :storyable, dependent: :destroy

    YOUTUBE_ID_RE = /(?:youtube\.com\/(?:watch\?(?:.*&)?v=|embed\/)|youtu\.be\/)([a-zA-Z0-9_-]{11})/

    attr_accessor :use_youtube_thumbnail

    validates :title, presence: true
    validates :description, presence: true
    validates :url, presence: true
    validates :featured_image, presence: true, unless: -> { use_youtube_thumbnail == "1" }

    def should_generate_new_friendly_id?
        title_changed?
    end

    def to_s
        title
    end

    def youtube_id
        url.to_s[YOUTUBE_ID_RE, 1]
    end

    def to_param
        slug
    end

    def thumbnail
        featured_image.variant(:thumb)
    end

    # The uploaded image, else YouTube's own thumbnail. A video saved with
    # "use the YouTube thumbnail" has no image when that download failed,
    # and the homepage and /videos used to crash on it.
    def thumbnail_url
        if featured_image.attached?
            Rails.application.routes.url_helpers.rails_blob_url(featured_image, only_path: true)
        elsif youtube_id
            "https://img.youtube.com/vi/#{youtube_id}/hqdefault.jpg"
        end
    end
end
