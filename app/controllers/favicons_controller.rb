# GET /favicon.ico
#
# Browsers, feed readers and crawlers ask for this path on their own, with
# no <link rel="icon"> to guide them (error pages, the RSS feed, the
# sitemap). A static public/favicon.ico would answer before Rails does and
# show the template's placeholder on a branded site, so the request comes
# here: the favicon uploaded in /admin/settings when there is one,
# public/icon.ico otherwise.
class FaviconsController < ApplicationController
  # No session cookie: it would stop CDNs/proxies honouring the public
  # cache header below.
  before_action { request.session_options[:skip] = true }

  # An icon has no language, and switch_locale would persist ?locale= in a cookie.
  skip_around_action :switch_locale

  def show
    expires_in 1.hour, public: true
    favicon = Setting.instance.favicon

    if favicon.attached?
      redirect_to rails_blob_path(favicon, locale: nil)
    else
      send_file Rails.public_path.join("icon.ico"), type: "image/x-icon", disposition: "inline"
    end
  end

  private

  # Whatever asks for a favicon gets one; never 406 it. ApplicationController's
  # allow_browser registers an anonymous callback that calls this method.
  def allow_browser(**) = nil
end
