# frozen_string_literal: true

class WatchlistController < ApplicationController
  def index
    @filters = params.permit(:kind, :gender_id, :viewing, :availability)
    @genders = Gender.order(:name)
    @works = Kaminari.paginate_array(WatchlistSelection.new(@filters).call).page(params[:page]).per(16)
  end
end
