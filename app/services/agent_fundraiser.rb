# frozen_string_literal: true

# How far each performer has got with a season's calendar fundraiser, for
# Claude's connector (McpTools::ListFundraiserProgress). This reaches a model
# provider, so it carries counts and dollars only: never who gave, their notes,
# when they gave or a performer's public link.
class AgentFundraiser
  UnknownSeason = Class.new(StandardError)

  # `season` is a year, like '2027'. Only seasons in `season_ids` can be asked for.
  def initialize(season:, season_ids:, ensemble: nil)
    seasons = Season.where(id: season_ids)
    @season = seasons.find_by(year: season) if season.is_a?(String)
    @ensemble = ensemble
    return if @season

    # The same answer whether the season is off limits or doesn't exist.
    available = seasons.order(:year).pluck(:year).join(', ').presence || 'none'
    raise UnknownSeason, "No such season. Available: #{available}"
  end

  def as_json(*)
    performers = memberships.map { |membership| performer_json(membership) }

    {
      season: @season.year,
      fundraiser_enabled: @season.calendar_fundraiser_enabled,
      totals: {
        performers: performers.size,
        complete: performers.count { |performer| performer[:complete] },
        raised: performers.sum { |performer| performer[:raised] }
      },
      performers: performers
    }.as_json
  end

  private

  # The join drops deleted users, whose roster rows are left behind.
  def memberships
    scope = @season.seasons_users.where(role: 'member')
    scope = scope.where(ensemble: @ensemble) if @ensemble
    scope.joins(:user).includes(:user).merge(User.order(:first_name, :last_name, :id))
  end

  def performer_json(membership)
    raised = raised_by_user.fetch(membership.user_id, 0)

    {
      name: membership.user.full_name,
      ensemble: membership.ensemble,
      dates_claimed: claimed_by_user.fetch(membership.user_id, 0),
      raised: raised,
      complete: raised >= Fundraiser::COMPLETE_DOLLARS
    }
  end

  # Summing the dates rather than `amount`, which is in cents: a date's number is its price in dollars.
  def raised_by_user
    @raised_by_user ||= donations.sum(:donation_date)
  end

  def claimed_by_user
    @claimed_by_user ||= donations.count
  end

  def donations
    Calendar::Donation.where(season_id: @season.id).group(:user_id)
  end
end
