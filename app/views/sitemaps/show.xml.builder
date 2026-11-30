xml.instruct! :xml, version: "1.0", encoding: "UTF-8"
xml.urlset xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9",
           "xmlns:xhtml": "http://www.w3.org/1999/xhtml" do
  @entries.each do |entry|
    multilingual = entry.paths.size > 1
    default_path = entry.paths[I18n.default_locale] || entry.paths.values.first

    entry.paths.each_value do |path|
      xml.url do
        xml.loc "#{@host}#{path}"
        xml.lastmod entry.lastmod.iso8601 if entry.lastmod
        xml.changefreq entry.changefreq if entry.changefreq
        xml.priority entry.priority if entry.priority
        if multilingual
          entry.paths.each do |locale, alt_path|
            xml.tag! "xhtml:link", rel: "alternate", hreflang: locale, href: "#{@host}#{alt_path}"
          end
          xml.tag! "xhtml:link", rel: "alternate", hreflang: "x-default", href: "#{@host}#{default_path}"
        end
      end
    end
  end
end
