# frozen_string_literal: true

# A season's rehearsals and competitions, for Claude's connector
# (McpTools::ListEvents). As with AgentConflicts, this reaches a model provider,
# so think twice before adding a field.
class AgentEvents
  UnknownSeason = Class.new(StandardError)
  InvalidRange = Class.new(StandardError)

  # `season` is a year, like '2027'. `from` and `to` are optional YYYY-MM-DD days.
  # `season_ids` limits which seasons can be asked for; nil means any.
  def initialize(season:, from: nil, to: nil, season_ids: nil)
    @season = find_season(season, season_ids)
    @from = parse_date(from, 'from')
    @to = parse_date(to, 'to')
    raise InvalidRange, 'to must not be before from' if @from && @to && @to < @from
  end

  def as_json(*)
    {
      season: @season.year,
      time_zone: Time.zone.tzinfo.name,
      events: events.map { |event| { name: event.name, start: event.start_date, end: event.end_date } }
    }.as_json
  end

  private

  def find_season(year, season_ids)
    seasons = season_ids.nil? ? Season.all : Season.where(id: season_ids)
    season = seasons.find_by(year: year) if year.is_a?(String)
    return season if season

    # The same answer whether the season is off limits or doesn't exist.
    raise UnknownSeason, "No such season. Available: #{seasons.order(:year).pluck(:year).join(', ')}"
  end

  def events
    scope = Event.where(season: @season)
    scope = scope.where(end_date: @from.beginning_of_day..) if @from
    scope = scope.where(start_date: ..@to.end_of_day) if @to
    scope.order(:start_date, :id)
  end

  def parse_date(value, label)
    return if value.nil?

    strict_date(value) || raise(InvalidRange, "#{label} must be a real date in YYYY-MM-DD format")
  end

  def strict_date(value)
    Date.iso8601(value) if value.is_a?(String) && value.match?(/\A\d{4}-\d{2}-\d{2}\z/)
  rescue Date::Error
    nil
  end
end
