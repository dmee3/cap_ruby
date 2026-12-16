# frozen_string_literal: true

module Api
  module Agent
    # What an AI agent needs to plan a rehearsal weekend, and nothing else.
    # Everything rendered here reaches a model provider and some members are
    # minors, so think twice before adding a field.
    class ConflictsController < BaseController
      MAX_DAYS = 14
      NOTE = 'Reasons are deliberately omitted. Ask a coordinator if one matters.'

      before_action :require_valid_range

      def index
        render(
          json: {
            from: @from,
            to: @to,
            time_zone: Time.zone.tzinfo.name,
            note: NOTE,
            conflicts: conflicts.filter_map { |conflict| conflict_json(conflict) },
            events: events.map { |event| event_json(event) }
          }
        )
      end

      private

      def conflicts
        overlapping(Conflict).includes(:conflict_status, user: :seasons_users)
      end

      def events
        overlapping(Event)
      end

      def overlapping(scope)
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

      def require_valid_range
        @from = parse_date(params[:from])
        @to = parse_date(params[:to])

        if @from.nil? || @to.nil?
          reject_range('from and to are required, as real dates in YYYY-MM-DD format')
        elsif @to < @from
          reject_range('to must not be before from')
        elsif (@to - @from).to_i >= MAX_DAYS
          reject_range("The range can cover at most #{MAX_DAYS} days, counting both ends")
        end
      end

      def parse_date(value)
        return unless value.is_a?(String) && value.match?(/\A\d{4}-\d{2}-\d{2}\z/)

        Date.iso8601(value)
      rescue Date::Error
        nil
      end

      def reject_range(message)
        render(json: { error: message }, status: :unprocessable_entity)
      end
    end
  end
end
