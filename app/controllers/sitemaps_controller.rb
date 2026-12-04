# GET /sitemap.xml
#
# Rendered on request from the database, so it always exists and never
# goes stale. (The old sitemap_generator setup wrote a file under
# public/sitemaps/ only after a story was published, which the
# non-root container user can't write, and nothing served /sitemap.xml.)
#
# Every page is listed once per locale it exists in, and each entry
# advertises its language versions via xhtml:link hreflang + x-default.
class SitemapsController < ApplicationController
  # No session cookie: it would stop CDNs/proxies honouring the public
  # cache header below.
  before_action { request.session_options[:skip] = true }

  # Every path below names its locale, so the request's own locale is
  # irrelevant, and switch_locale would persist ?locale= in a cookie.
  skip_around_action :switch_locale

  def show
    @host    = helpers.site_url
    @entries = entries
    expires_in 1.hour, public: true
    render formats: :xml
  end

  private

  # Crawlers and XML validators aren't "modern browsers"; never 406 them.
  # ApplicationController's allow_browser registers an anonymous callback
  # (so skip_before_action can't name it) that calls this method.
  def allow_browser(**) = nil

  Entry = Struct.new(:paths, :lastmod, :changefreq, :priority, keyword_init: true)

  def entries
    list = []
    add = ->(locales: I18n.available_locales, **opts, &path_for) {
      list << Entry.new(paths: locales.index_with { |l| path_for.call(l) }, **opts)
    }

    add.call(changefreq: "daily",   priority: 1.0) { |l| root_path(locale: l) }
    add.call(changefreq: "monthly", priority: 0.5) { |l| about_path(locale: l) }
    add.call(changefreq: "monthly", priority: 0.3) { |l| colophon_path(locale: l) }
    add.call(changefreq: "daily",   priority: 0.7) { |l| articles_path(locale: l) }
    add.call(changefreq: "weekly",  priority: 0.6) { |l| videos_path(locale: l) }

    # Markdown pages: only the locales that have their own source file.
    PagesController::SLUGS.each do |slug|
      locales = PagesController.available_locales(slug)
      next if locales.empty?
      add.call(locales: locales, changefreq: "monthly", priority: 0.3) do |l|
        public_send("#{slug.tr('-', '_')}_path", locale: l)
      end
    end

    # Only the columns the URLs and lastmod need.
    # An article is written in one language and every locale serves the
    # same body, so only the URL in its own language is listed (it is the
    # page's canonical; see articles/show).
    Article.published.select(:id, :slug, :language, :updated_at).find_each do |article|
      add.call(locales: [ article.primary_locale ], lastmod: article.updated_at, changefreq: "weekly", priority: 0.8) do |l|
        article_path(article, locale: l)
      end
    end

    # Unpublished videos 404 in VideosController#show.
    Video.joins(:story).where(stories: { is_published: true }).select(:id, :slug, :updated_at).find_each do |video|
      add.call(lastmod: video.updated_at, changefreq: "monthly", priority: 0.7) { |l| video_path(video, locale: l) }
    end

    # A category page lists only the articles its reader can read, so it is
    # listed only in the locales where it has some.
    category_locales = Hash.new { |h, k| h[k] = [] }
    I18n.available_locales.each do |l|
      Article.published.readable_in(l).distinct.pluck(:category_id).each { |id| category_locales[id] << l }
    end
    Category.active.not_deleted.where(id: category_locales.keys).select(:id, :slug, :updated_at).find_each do |category|
      add.call(locales: category_locales[category.id], lastmod: category.updated_at, changefreq: "weekly", priority: 0.6) do |l|
        category_path(category, locale: l)
      end
    end

    # A tag with one article is that article's listing again; only tags
    # that group several are worth a crawl. Counted per locale, since a tag
    # page lists only the articles its reader can read (Article.readable_in).
    tag_locales = Hash.new { |h, k| h[k] = [] }
    I18n.available_locales.each do |l|
      Tag.joins(:articles).merge(Article.published.readable_in(l))
         .group("tags.id").having("COUNT(*) > 1").pluck("tags.id")
         .each { |id| tag_locales[id] << l }
    end
    Tag.not_deleted.where(id: tag_locales.keys).select(:id, :slug).find_each do |tag|
      add.call(locales: tag_locales[tag.id], changefreq: "weekly", priority: 0.5) { |l| tag_path(tag, locale: l) }
    end

    Author.active.not_deleted.select(:id, :updated_at).find_each do |author|
      add.call(lastmod: author.updated_at, changefreq: "monthly", priority: 0.5) { |l| author_path(author, locale: l) }
    end

    list
  end
end
