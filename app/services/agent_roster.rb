# frozen_string_literal: true

# Who marches in a season, for both the token API (Api::Agent::RostersController)
# and Claude's connector (McpTools::ListRoster). As with AgentConflicts, this
# reaches a model provider, so think twice before adding a field.
class AgentRoster
  UnknownSeason = Class.new(StandardError)

  # `season` is a year, like '2027'. `season_ids` limits which can be asked for; nil means any.
  def initialize(season:, ensemble: nil, season_ids: nil)
    seasons = season_ids.nil? ? Season.all : Season.where(id: season_ids)
    @season = seasons.find_by(year: season) if season.is_a?(String)
    @ensemble = ensemble
    return if @season

    # The same answer whether the season is off limits or doesn't exist.
    raise UnknownSeason, "No such season. Available: #{seasons.order(:year).pluck(:year).join(', ')}"
  end

  def as_json(*)
    { season: @season.year, members: memberships.map { |membership| member_json(membership) } }.as_json
  end

  private

  # The join drops deleted users, whose roster rows are left behind.
  def memberships
    scope = @season.seasons_users.where(role: 'member')
    scope = scope.where(ensemble: @ensemble) if @ensemble
    scope.joins(:user).includes(:user).merge(User.order(:first_name, :last_name, :id))
  end

  def member_json(membership)
    { name: membership.user.full_name, ensemble: membership.ensemble, section: membership.section }
  end
end
