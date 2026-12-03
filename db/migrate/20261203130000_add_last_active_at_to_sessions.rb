# Sessions get a last activity time, so they can expire (Session#expired?).
class AddLastActiveAtToSessions < ActiveRecord::Migration[8.1]
  def up
    add_column :sessions, :last_active_at, :datetime
    execute "UPDATE sessions SET last_active_at = COALESCE(updated_at, created_at)"
    change_column_null :sessions, :last_active_at, false
  end

  def down
    remove_column :sessions, :last_active_at
  end
end
