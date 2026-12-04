# The language an article is written in, which can differ from the locale of
# the page around it: every article is served under each locale with the same
# body. It sets the canonical URL and the JSON-LD inLanguage, and which
# locales list the article. "ja_en" is a Japanese article followed by an
# English version in the same body. Existing articles default to English, the
# default locale; set Japanese ones in the admin after migrating.
class AddLanguageToArticles < ActiveRecord::Migration[8.1]
  def change
    add_column :articles, :language, :string, null: false, default: "en"
  end
end
