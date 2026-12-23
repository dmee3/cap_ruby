# frozen_string_literal: true

# Where each member stands on dues in a season, for Claude's connector
# (McpTools::ListDues). This sends payment standing to a model provider, so it
# gives totals only: never a single payment, how it was paid, its notes or its
# Stripe ids. Money is in cents, as in the database.
class AgentDues
  UnknownSeason = Class.new(StandardError)

  # `season` is a year, like '2027'. `season_ids` has no nil-means-every-season
  # form, because nobody may read every season's dues.
  def initialize(season:, season_ids:, ensemble: nil, behind_only: false, on: Date.current)
    seasons = Season.where(id: season_ids)
    @season = seasons.find_by(year: season) if season.is_a?(String)
    @ensemble = ensemble
    @behind_only = behind_only
    @on = on
    return if @season

    # The same answer whether the season is off limits or doesn't exist.
    raise UnknownSeason, "No such season. Available: #{seasons.order(:year).pluck(:year).join(', ')}"
  end

  def as_json(*)
    rows = members.map { |member| member_json(member) }
    rows = rows.select { |row| row[:balance_cents].negative? } if @behind_only
    { season: @season.year, as_of: @on, members: rows, totals: totals(rows) }.as_json
  end

  private

  def members
    members = User.members_for_season(@season.id).with_payments.includes(seasons_users: :season).to_a.uniq
    members = members.select { |member| member.ensemble_for(@season.id) == @ensemble } if @ensemble
    members.sort_by { |member| [member.first_name.to_s.downcase, member.last_name.to_s.downcase, member.id] }
  end

  def member_json(member)
    schedule = member.payment_schedule_for(@season.id)
    due = schedule ? schedule.scheduled_to_date(@on) : 0
    paid = member.amount_paid_for(@season.id)
    {
      name: member.full_name,
      ensemble: member.ensemble_for(@season.id),
      section: member.section_for(@season.id),
      due_to_date_cents: due,
      paid_cents: paid,
      balance_cents: paid - due,
      total_dues_cents: member.total_dues_for(@season.id),
      next_payment: schedule && next_payment(member)
    }
  end

  # The first installment after today that the member's payments so far don't
  # already cover, with only the part still owed.
  def next_payment(member)
    entry = member.remaining_payments_for(@season.id).find { |e| e[:pay_date] > @on && e[:amount].positive? }
    entry && { date: entry[:pay_date], amount_cents: entry[:amount] }
  end

  def totals(rows)
    {
      member_count: rows.size,
      behind_count: rows.count { |row| row[:balance_cents].negative? },
      due_to_date_cents: rows.sum { |row| row[:due_to_date_cents] },
      paid_cents: rows.sum { |row| row[:paid_cents] },
      behind_cents: -rows.sum { |row| [row[:balance_cents], 0].min }
    }
  end
end
