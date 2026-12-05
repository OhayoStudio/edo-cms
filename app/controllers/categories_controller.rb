class CategoriesController < ApplicationController
  # GET /categories
  def index
    @categories = Category.all
  end

  # GET /categories/:id
  def show
    @category = Category.friendly.find(params[:id])
    @articles = @category.articles.published.readable_in(I18n.locale).order(published_at: :desc, id: :desc).page(params[:page])
    # Language versions only where the category lists something (read by the layout's hreflang links).
    @alternate_locales = I18n.available_locales.select { |l| @category.articles.published.readable_in(l).exists? }
    @categories = Category.all
    render "articles/index"
  end
end
