# frozen_string_literal: true

class RankwiseArticlesController < ApplicationController
  def index
    @articles = RankwiseArticle.published.order(:updated_at)
  end

  def show
    @article = RankwiseArticle.published.find_by!(slug: params[:slug])
  end
end
