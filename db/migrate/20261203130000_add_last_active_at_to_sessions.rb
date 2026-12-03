# Sessions get a last activity time, so they can expire (Session#expired?).
# Existing rows start a fresh idle window (sessions never recorded activity
# before), and the database default keeps a release without this column
# working during a rolling deploy.
class AddLastActiveAtToSessions < ActiveRecord::Migration[8.1]
  def change
    add_column :sessions, :last_active_at, :datetime, null: false, default: -> { "CURRENT_TIMESTAMP" }
  end
end
