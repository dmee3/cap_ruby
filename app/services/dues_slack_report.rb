# frozen_string_literal: true

# The twice-weekly dues update for the admins' Slack channel: where each
# ensemble stands against its schedules, and who is behind in each.
class DuesSlackReport
  # Slack rejects the whole post if any section's text runs past 3,000
  # characters, so a long behind list is cut short with a count instead.
  SECTION_LIMIT = 2_900
  # What the admins call the ensembles; the database keeps the long names.
  ENSEMBLE_NAMES = { 'World' => 'CCW' }.freeze

  # Tuesday's update goes out in the evening, after the Monday-night payment
  # entry, and Thursday's in the morning. Heroku Scheduler runs the task once in
  # the morning and once in the evening, and each run posts only in its own slot.
  def self.post_time?(time)
    (time.tuesday? && time.hour >= 12) || (time.thursday? && time.hour < 12)
  end

  def self.payload(season)
    new(season).payload
  end

  def initialize(season)
    @season = season
    @rows = DuesBreakdown.call(season.id)
  end

  def payload
    title = "Dues update · #{Date.current.strftime('%a %b %-d')}"
    {
      text: title,
      blocks: [
        { type: 'header', text: { type: 'plain_text', text: title } },
        { **mrkdwn_section(season_line), fields: @rows.map { |r| { type: 'mrkdwn', text: ensemble_stats(r) } } },
        *behind_sections.flat_map { |s| [{ type: 'divider' }, s] },
        { type: 'divider' },
        { type: 'context', elements: [{ type: 'mrkdwn', text: "<#{dashboard_url}|Open the admin dashboard>" }] }
      ]
    }
  end

  private

  def mrkdwn_section(text)
    { type: 'section', text: { type: 'mrkdwn', text: text } }
  end

  def season_line
    collected = @rows.sum { |r| r[:collected_cents] }
    due = @rows.sum { |r| r[:due_cents] }
    "*#{@season.year} season:* #{money(collected)} collected of #{money(due)} due to date"
  end

  def ensemble_stats(row)
    <<~TEXT.chomp
      *#{ensemble_name(row[:ensemble])}* · #{row[:member_count]} #{'member'.pluralize(row[:member_count])}
      #{money(row[:collected_cents])} of #{money(row[:due_cents])} due
      :red_circle: #{row[:behind_count]} behind · #{money(row[:behind_cents])}
      :large_green_circle: #{row[:ahead_count]} ahead · #{money(row[:ahead_cents])}
    TEXT
  end

  # One section per ensemble with anyone behind, in the same order as the stats.
  def behind_sections
    members = DashboardUtilities.behind_members(@season.id)
    return [mrkdwn_section('*Nobody is behind on dues* :tada:')] if members.empty?

    by_ensemble = members.group_by { |m| m[:ensemble] || DuesBreakdown::NO_ENSEMBLE }
    @rows.filter_map do |row|
      group = by_ensemble[row[:ensemble]]
      group && mrkdwn_section(behind_list(row[:ensemble], group.sort_by { |m| -m[:past_due_cents] }))
    end
  end

  def behind_list(ensemble, members)
    text = ":red_circle: *#{ensemble_name(ensemble)} behind (#{members.size})*"
    members.each_with_index do |m, i|
      line = "\n• #{money(m[:past_due_cents])} · #{m[:name]}#{" (#{m[:instrument]})" if m[:instrument].present?}"
      return "#{text}\n…and #{members.size - i} more" if text.length + line.length > SECTION_LIMIT

      text += line
    end
    text
  end

  def ensemble_name(name)
    ENSEMBLE_NAMES.fetch(name, name)
  end

  def money(cents)
    ActiveSupport::NumberHelper.number_to_currency(cents / 100.0, precision: (cents % 100).zero? ? 0 : 2)
  end

  def dashboard_url
    Rails.application.routes.url_helpers.admin_home_url(**Rails.application.config.action_mailer.default_url_options)
  end
end
