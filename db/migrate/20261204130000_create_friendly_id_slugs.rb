# Slug history for tags, so a tag whose slug is corrected keeps answering
# at its old URL (TagsController redirects it). Every current tag slug is
# recorded now: FriendlyId only records slugs saved after this exists.
class CreateFriendlyIdSlugs < ActiveRecord::Migration[8.1]
  def up
    create_table :friendly_id_slugs do |t|
      t.string :slug, null: false
      t.bigint :sluggable_id, null: false
      t.string :sluggable_type, limit: 50
      t.string :scope
      t.datetime :created_at
    end
    add_index :friendly_id_slugs, [ :sluggable_type, :sluggable_id ]
    add_index :friendly_id_slugs, [ :slug, :sluggable_type ]
    add_index :friendly_id_slugs, [ :slug, :sluggable_type, :scope ], unique: true
    # Postgres treats NULL scopes as distinct, so the index above doesn't stop
    # two unscoped rows with the same slug (every tag row is unscoped).
    add_index :friendly_id_slugs, [ :slug, :sluggable_type ], unique: true, where: "scope IS NULL",
              name: "index_friendly_id_slugs_on_unscoped_slug_and_type"

    execute <<~SQL
      INSERT INTO friendly_id_slugs (slug, sluggable_id, sluggable_type, created_at)
      SELECT DISTINCT ON (slug) slug, id, 'Tag', CURRENT_TIMESTAMP
      FROM tags WHERE slug IS NOT NULL AND slug <> ''
      ORDER BY slug, id
    SQL
  end

  def down
    drop_table :friendly_id_slugs
  end
end
