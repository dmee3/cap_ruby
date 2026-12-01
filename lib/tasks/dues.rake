# frozen_string_literal: true

namespace :dues do
  # Heroku Scheduler only runs daily, so this is scheduled every morning and
  # does nothing except on the post days. FORCE=1 posts regardless.
  desc 'Post the dues update to Slack (Mondays and Thursdays)'
  task post_to_slack: :environment do
    today = Date.current
    unless ENV['FORCE'].present? || DuesSlackReport.post_day?(today)
      Rails.logger.info("[DUES SLACK] #{today.strftime('%A')} is not a post day; skipping")
      next
    end

    # Jobs have no current season; the latest one is the one collecting dues.
    season = Season.order(:year).last
    External::SlackWebhook.post(ENV.fetch('SLACK_DUES_WEBHOOK_URL', nil), DuesSlackReport.payload(season, on: today))
    Rails.logger.info("[DUES SLACK] Posted the #{season.year} dues update")
  rescue StandardError => e
    Rails.logger.error("[DUES SLACK] #{e.class}: #{e.message}")
    Rollbar.error(e) if defined?(Rollbar)
    exit 1
  end
end
