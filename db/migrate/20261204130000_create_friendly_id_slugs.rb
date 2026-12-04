# Slug history for tags, so a tag whose slug is corrected keeps answering
# at its old URL (TagsController redirects it). Every current tag slug is
# recorded now: FriendlyId only records slugs saved after this exists.
class CreateFriendlyIdSlugs < ActiveRecord::Migration[8.1]
  def up
    create_table :friendly_id_slugs do |t|
      t.string :slug, null: false
      t.integer :sluggable_id, null: false
      t.string :sluggable_type, limit: 50
      t.string :scope
      t.datetime :created_at
    end
    add_index :friendly_id_slugs, [ :sluggable_type, :sluggable_id ]
    add_index :friendly_id_slugs, [ :slug, :sluggable_type ]
    add_index :friendly_id_slugs, [ :slug, :sluggable_type, :scope ], unique: true

    execute <<~SQL
      INSERT INTO friendly_id_slugs (slug, sluggable_id, sluggable_type, created_at)
      SELECT slug, id, 'Tag', CURRENT_TIMESTAMP FROM tags WHERE slug IS NOT NULL AND slug <> ''
    SQL
  end

  def down
    drop_table :friendly_id_slugs
  end
end
