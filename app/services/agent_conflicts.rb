# frozen_string_literal: true

# What an AI agent needs to plan a rehearsal weekend, and nothing else, for both
# the token API (Api::Agent::ConflictsController) and Claude's connector
# (McpTools::ListAbsences). Everything returned here reaches a model provider,
# so think twice before adding a field.
class AgentConflicts
  InvalidRange = Class.new(StandardError)

  MAX_DAYS = 14
  NOTE = 'Reasons are deliberately omitted. Ask a coordinator if one matters.'

  # `season_ids` limits the results to those seasons; nil means every season.
  def initialize(from:, to:, ensemble: nil, season_ids: nil)
    @from = parse_date(from)
    @to = parse_date(to)
    @ensemble = ensemble
    @season_ids = season_ids
    check_range
  end

  def as_json(*)
    {
      from: @from,
      to: @to,
      time_zone: Time.zone.tzinfo.name,
      note: NOTE,
      conflicts: conflicts.filter_map { |conflict| conflict_json(conflict) },
      events: overlapping(Event).map { |event| event_json(event) },
      **season_limit
    }.as_json
  end

  private

  # Without this, a season the person can't see looks like one where nobody is absent.
  def season_limit
    return {} if @season_ids.nil?

    { seasons: Season.where(id: @season_ids).order(:year).pluck(:year) }
  end

  def conflicts
    overlapping(Conflict).includes(:conflict_status, user: :seasons_users)
  end

  def overlapping(scope)
    scope = scope.where(season_id: @season_ids) unless @season_ids.nil?
    scope
      .where(end_date: @from.beginning_of_day.., start_date: ..@to.end_of_day)
      .order(:start_date, :id)
  end

  # With no logged-in user there is no current season, so each conflict is
  # read against the season it was filed under.
  def conflict_json(conflict)
    member = conflict.user
    membership = member.seasons_users.find { |row| row.season_id == conflict.season_id }
    return if member.deleted? || membership.nil? || membership.removed?
    return if @ensemble && membership.ensemble != @ensemble

    {
      name: member.full_name,
      ensemble: membership.ensemble,
      section: membership.section,
      start: conflict.start_date,
      end: conflict.end_date,
      status: conflict.status.name
    }
  end

  def event_json(event)
    { name: event.name, start: event.start_date, end: event.end_date }
  end

  def check_range
    if @from.nil? || @to.nil?
      raise InvalidRange, 'from and to are required, as real dates in YYYY-MM-DD format'
    elsif @to < @from
      raise InvalidRange, 'to must not be before from'
    elsif (@to - @from).to_i >= MAX_DAYS
      raise InvalidRange, "The range can cover at most #{MAX_DAYS} days, counting both ends"
    end
  end

  def parse_date(value)
    return unless value.is_a?(String) && value.match?(/\A\d{4}-\d{2}-\d{2}\z/)

    Date.iso8601(value)
  rescue Date::Error
    nil
  end
end
