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
    # By slug, as Story#to_param builds the URL. Drafts and unpublished stories stay private.
    @story = Story.published.find_by!(slug: params[:id])
    # A story left behind by a deleted record, or wrapping an article taken off
    # the site (archived, back to draft), is not public either.
    storyable = @story.storyable
    raise ActiveRecord::RecordNotFound if storyable.nil? || (storyable.is_a?(Article) && !storyable.published?)

    respond_to do |format|
      # A story only wraps an article or a video: the page is theirs. Permanent
      # only when the URL names its locale; otherwise the target's locale comes
      # from a cookie or Accept-Language and must not be cached as permanent.
      format.html { redirect_to polymorphic_path(storyable), status: params[:locale].present? ? :moved_permanently : :found }
      format.json
    end
  end
end
