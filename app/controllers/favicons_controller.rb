# GET /favicon.ico
#
# Browsers, feed readers and crawlers ask for this path on their own, with
# no <link rel="icon"> to guide them (error pages, the RSS feed, the
# sitemap). A static public/favicon.ico would answer before Rails does and
# show the template's placeholder on a branded site, so the request comes
# here: the favicon uploaded in /admin/settings when there is one,
# public/icon.ico otherwise.
#
# Not an ApplicationController: an icon has no locale to switch (or to
# remember in a cookie), and whatever asks for one gets it, old browsers
# included.
class FaviconsController < ActionController::Base
  # No session cookie: it would stop CDNs/proxies honouring the public
  # cache header below.
  before_action { request.session_options[:skip] = true }

  def show
    favicon = Setting.instance.favicon

    if favicon.attached?
      # Not cached: replacing the favicon deletes the old file, and a cached
      # redirect would keep pointing at it.
      redirect_to rails_blob_path(favicon)
    else
      expires_in 1.hour, public: true
      send_file Rails.public_path.join("icon.ico"), type: "image/x-icon", disposition: "inline"
    end
  end
end
