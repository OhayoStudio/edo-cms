class TagsController < ApplicationController
  # GET /tags
  def index
    @tags = Tag.all
  end

  # GET /tags/:id
  def show
    @tag = Tag.friendly.find(params[:id])
    # An old slug (kept in the slug history) or a numeric id: send it to
    # the tag's current URL so links and search results keep working. The
    # locale is the URL's own (none for an unprefixed one, never the
    # cookie's: a 301 is cached), and the page is kept.
    if @tag.slug.present? && params[:id] != @tag.slug
      # Only values the route accepts: an unknown ?locale= or a nested ?page[]
      # would make the URL helper raise instead of redirecting.
      locale = params[:locale].presence_in(I18n.available_locales.map(&:to_s))
      page = params[:page].presence if params[:page].is_a?(String)
      return redirect_to tag_path(@tag.slug, locale: locale, page: page), status: :moved_permanently
    end

    @articles = @tag.articles.published.readable_in(I18n.locale).page(params[:page])
    # Language versions only where the tag lists something (read by the layout's hreflang links).
    @alternate_locales = I18n.available_locales.select { |l| @tag.articles.published.readable_in(l).exists? }
    @tags = Tag.all
    @categories = Category.all
    render "articles/index"
  end
end
