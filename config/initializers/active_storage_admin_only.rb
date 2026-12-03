# Active Storage's direct-upload endpoint (POST /rails/active_storage/direct_uploads) is
# open to anyone by default: with the CSRF token any public page carries, a visitor
# could create a blob, PUT a file of their choice into the site's storage (the upload
# URL it returns), then link to it under this domain. Only the admin uploads files
# (forms and the rich-text editor), so the endpoint needs a signed-in session.
# JSON clients get a status, not a redirect.
Rails.application.config.to_prepare do
  ActiveStorage::DirectUploadsController.include(Authentication)
  ActiveStorage::DirectUploadsController.class_eval do
    private

    def request_authentication
      head :unauthorized
    end
  end
end
