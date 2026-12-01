# frozen_string_literal: true

# The twice-weekly dues update for the admins' Slack channel: where each
# ensemble stands against its schedules, what's been entered since the last
# update, and who is behind.
class DuesSlackReport
  POST_DAYS = %i[monday thursday].freeze
  BEHIND_LIST_LIMIT = 25

  def self.post_day?(date)
    POST_DAYS.any? { |day| date.public_send(:"#{day}?") }
  end

  def self.payload(season, on: Date.current)
    new(season, on).payload
  end

  def initialize(season, on)
    @season = season
    @on = on
  end

  def payload
    {
      text: "Dues update for #{@on.strftime('%a %b %-d')}",
      blocks: [
        { type: 'header', text: { type: 'plain_text', text: "Dues update · #{@on.strftime('%a %b %-d')}" } },
        section(overview),
        section(new_payments),
        section(behind),
        { type: 'context', elements: [{ type: 'mrkdwn', text: "<#{dashboard_url}|Open the admin dashboard>" }] }
      ]
    }
  end

  # Monday covers Thursday onward, Thursday covers Monday onward. Counted by
  # when a payment was entered, not its date_paid, so a Venmo payment keyed in
  # days late still shows up once instead of landing in a window already posted.
  def since
    (1..7).map { |n| @on - n }.find { |d| self.class.post_day?(d) }
  end

  private

  def section(text)
    { type: 'section', text: { type: 'mrkdwn', text: text } }
  end

  def overview
    rows = DuesBreakdown.call(@season.id, on: @on)
    lines = rows.map do |r|
      "*#{r[:ensemble]}* (#{r[:member_count]}): #{money(r[:collected_cents])} collected of " \
        "#{money(r[:due_cents])} due · #{r[:behind_count]} behind (#{money(r[:behind_cents])}) · " \
        "#{r[:ahead_count]} ahead (#{money(r[:ahead_cents])})"
    end
    total_collected = rows.sum { |r| r[:collected_cents] }
    total_due = rows.sum { |r| r[:due_cents] }
    ["*#{@season.year} season:* #{money(total_collected)} collected of #{money(total_due)} due to date",
     *lines].join("\n")
  end

  def new_payments
    payments = Payment.for_season(@season.id)
                      .includes(:user, :payment_type)
                      .where(created_at: since.beginning_of_day...@on.beginning_of_day)
                      .order(:created_at)
    return "*Payments entered since #{since.strftime('%a %-m/%-d')}:* none" if payments.empty?

    lines = payments.map do |p|
      "• #{p.user.full_name} · #{money(p.amount)} #{p.payment_type.name} (paid #{p.date_paid.strftime('%-m/%-d')})"
    end
    ["*Payments entered since #{since.strftime('%a %-m/%-d')}:* #{payments.size} for #{money(payments.sum(&:amount))}",
     *lines].join("\n")
  end

  def behind
    members = DashboardUtilities.behind_members(@season.id).sort_by { |m| -m[:past_due_cents] }
    return '*Behind on dues:* nobody' if members.empty?

    lines = members.first(BEHIND_LIST_LIMIT).map do |m|
      "• #{m[:name]}#{" (#{m[:section]})" if m[:section].present?} · #{money(m[:past_due_cents])} past due"
    end
    lines << "…and #{members.size - BEHIND_LIST_LIMIT} more" if members.size > BEHIND_LIST_LIMIT
    ["*Behind on dues:* #{members.size}", *lines].join("\n")
  end

  def money(cents)
    ActiveSupport::NumberHelper.number_to_currency(cents / 100.0, precision: (cents % 100).zero? ? 0 : 2)
  end

  def dashboard_url
    Rails.application.routes.url_helpers.admin_home_url(**Rails.application.config.action_mailer.default_url_options)
  end
end
