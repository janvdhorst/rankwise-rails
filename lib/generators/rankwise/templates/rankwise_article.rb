# frozen_string_literal: true

# Stores articles published from Rankwise. Upserted by `rankwise_id`
# (Rankwise's article UUID), so a republish updates in place.
#
# Feel free to add your own scopes, validations, or associations. The
# Rankwise::Stores::ActiveRecord store only writes the columns it knows about.
class RankwiseArticle < ApplicationRecord
  scope :published, -> { where(status: "published") }

  validates :slug, uniqueness: true

  def published?
    status == "published"
  end
end
