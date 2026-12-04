json.extract! author, :id, :first_name, :last_name, :bio, :website, :slug, :twitter_handle, :linkedin_url, :github_username, :created_at, :updated_at
json.url author_url(author, format: :json)
json.avatar(author.avatar.attached? ? url_for(author.avatar) : nil)
