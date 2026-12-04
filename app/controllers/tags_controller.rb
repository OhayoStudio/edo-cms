class TagsController < ApplicationController
  # GET /tags
  def index
    @tags = Tag.all
  end

  # GET /tags/:id
  def show
    @tag = Tag.friendly.find(params[:id])
    @articles = @tag.articles.published.readable_in(I18n.locale).page(params[:page])
    # Language versions only where the tag lists something (read by the layout's hreflang links).
    @alternate_locales = I18n.available_locales.select { |l| @tag.articles.published.readable_in(l).exists? }
    @tags = Tag.all
    @categories = Category.all
    render "articles/index"
  end
end
