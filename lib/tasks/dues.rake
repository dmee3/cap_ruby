# frozen_string_literal: true

namespace :dues do
  # Heroku Scheduler only runs daily, so this is scheduled every morning (9 AM
  # Eastern, for Thursdays) and every evening (5 PM Eastern, for Tuesdays), and
  # does nothing outside those post times. FORCE=1 posts regardless.
  desc 'Post the dues update to Slack (Tuesday evenings and Thursday mornings)'
  task post_to_slack: :environment do
    now = Time.current
    unless ENV['FORCE'].present? || DuesSlackReport.post_time?(now)
      Rails.logger.info("[DUES SLACK] #{now.strftime('%A %-l %p')} is not a post time; skipping")
      next
    end

    # Jobs have no current season; the latest one is the one collecting dues.
    season = Season.order(:year).last
    External::SlackWebhook.post(ENV.fetch('SLACK_DUES_WEBHOOK_URL', nil), DuesSlackReport.payload(season))
    Rails.logger.info("[DUES SLACK] Posted the #{season.year} dues update")
  rescue StandardError => e
    Rails.logger.error("[DUES SLACK] #{e.class}: #{e.message}")
    Rollbar.error(e) if defined?(Rollbar)
    exit 1
  end
end
