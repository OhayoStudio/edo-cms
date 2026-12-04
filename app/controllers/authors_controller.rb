class AuthorsController < ApplicationController
  # GET /authors/:id
  def show
    @author = Author.not_deleted.find(params[:id])
  end
end
