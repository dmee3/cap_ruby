# frozen_string_literal: true

# == Schema Information
#
# Table name: seasons_users
#
#  id        :integer          not null, primary key
#  ensemble  :string
#  role      :string           not null
#  section   :string
#  season_id :integer
#  user_id   :integer
#
# Indexes
#
#  index_seasons_users_on_season_id  (season_id)
#  index_seasons_users_on_user_id    (user_id)
#
class SeasonsUser < ApplicationRecord
  # The roles an admin can assign. Deliberately excludes REMOVED_ROLE: the role
  # dropdown is built from this list, and removal is an action with its own
  # side effects (see SeasonRemovalService), not something to pick from a menu.
  ROLES = %w[member staff coordinator admin].freeze

  # Someone taken off a season's roster mid-season. The row stays so the season
  # keeps a record of them, so their dues stop where they were, and so the
  # people-facing screens can say "removed" rather than going quiet.
  REMOVED_ROLE = 'removed'

  ENSEMBLES = %w[World CC2].freeze

  SECTIONS_BY_GROUP = {
    'Battery' => %w[Snare Tenors Bass Cymbals],
    'Front' => %w[Woods Metals Electronics Auxiliary],
    'Visual' => %w[Visual]
  }.freeze

  # Excluding the one role that means "not on this roster" rather than
  # whitelisting ROLES: a row carrying anything else is a real membership, and a
  # whitelist would silently drop a season from anyone whose role this app
  # stopped assigning.
  scope :active, -> { where.not(role: REMOVED_ROLE) }

  belongs_to :season
  belongs_to :user

  # One row per person per season. Without this, a nested update that omits the
  # row's id silently creates a SECOND row for the same season, and every
  # role_for / section_for / ensemble_for lookup takes `.first` — so which role
  # wins comes down to row order.
  validates :user_id, uniqueness: { scope: :season_id }

  # `user.seasons << season` builds a row with no role, which nobody can switch
  # to or be routed from; this makes it a failed save instead.
  validates :role, presence: true

  def removed?
    role == REMOVED_ROLE
  end
end
