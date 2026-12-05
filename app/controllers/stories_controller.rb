class StoriesController < ApplicationController
  # GET / (root)
  def index
    # preload(:storyable) avoids an N+1 when the story partials read
    # story.storyable for both rendering and the fragment cache key.
    @top_story = Story.published.readable_in(I18n.locale).recent.with_slug.top.preload(:storyable).first
    recent = Story.published.readable_in(I18n.locale).recent.with_slug
    recent = recent.where.not(id: @top_story.id) if @top_story
    @recent_stories = recent.limit(6).preload(:storyable).to_a
    @videos = Video.joins(:story).where(stories: { is_published: true }).order("stories.published_at desc").limit(3)

    # Most-recent published Article-story per category in a single query
    # (Postgres DISTINCT ON), replacing the previous query-per-category loop.
    @latest_stories_by_category =
      Story.published
           .joins("INNER JOIN articles ON stories.storyable_type = 'Article' AND stories.storyable_id = articles.id")
           .merge(Article.readable_in(I18n.locale))
           .where.not("articles.category_id" => nil)
           .select("DISTINCT ON (articles.category_id) stories.*")
           .order(Arel.sql("articles.category_id, stories.published_at DESC"))
           .preload(:storyable)
           .to_a
           .sort_by { |s| s.published_at || Time.at(0) }
           .reverse
  end

  # GET /stories/:id
  def show
    # By slug, as Story#to_param builds the URL. Drafts and unpublished stories
    # stay private, and so does a story left behind by a deleted record or
    # wrapping an article that is off the site (the same test as
    # Article.published). Slugs aren't unique across stories: the newest
    # public one wins over an older orphan with the same slug.
    @story = Story.published.where(slug: params[:id]).order(id: :desc).preload(:storyable)
                  .find { |story| public_storyable?(story.storyable) }
    raise ActiveRecord::RecordNotFound unless @story

    storyable = @story.storyable

    respond_to do |format|
      # A story only wraps an article or a video: the page is theirs. Permanent
      # only when the URL names a locale the site has; otherwise the target's
      # locale comes from a cookie or Accept-Language and must not be cached
      # as permanent.
      format.html { redirect_to polymorphic_path(storyable), status: url_locale ? :moved_permanently : :found }
      format.json
    end
  end
  private

  def public_storyable?(storyable)
    return false if storyable.nil?
    return storyable.published? && storyable.published_at.present? if storyable.is_a?(Article)

    true
  end
end
