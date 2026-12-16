# frozen_string_literal: true

module McpTools
  class ListAbsences < MCP::Tool
    tool_name 'list_absences'
    title 'List absences'
    description <<~TEXT.squish
      Lists when Cap City Percussion people can't be at rehearsal (the app calls these conflicts), plus the
      events overlapping the same dates. Covers at most #{AgentConflicts::MAX_DAYS} days per call, counting both
      ends, in Eastern time; call it again for a longer stretch. Each absence has a name, ensemble, section, start,
      end and status. Check the status: denied and resolved ones are included. An ensemble filter also leaves out
      staff who have no ensemble, and does not narrow the events, which belong to everyone. Reasons are never
      included. Results cover only the seasons listed under seasons, the ones the connected person runs. A season is
      named for the year it ends: 2027 runs from fall 2026 to spring 2027. If the dates fall in a season that isn't
      listed, empty results mean the person has no access to it, not that nobody is absent, so say so.
    TEXT

    input_schema(
      properties: {
        from: { type: 'string', description: 'First day, as YYYY-MM-DD' },
        to: { type: 'string', description: 'Last day, as YYYY-MM-DD, included in the results' },
        ensemble: {
          type: 'string',
          enum: SeasonsUser::ENSEMBLES,
          description: 'Only people in this ensemble. Leave out for everyone.'
        }
      },
      required: %w[from to],
      additionalProperties: false
    )

    annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

    def self.call(from:, to:, server_context:, ensemble: nil)
      # fetch, because nil here would mean every season.
      season_ids = server_context.fetch(:season_ids)
      report = AgentConflicts.new(from: from, to: to, ensemble: ensemble, season_ids: season_ids)
      respond(report.to_json)
    rescue AgentConflicts::InvalidRange => e
      respond(e.message, error: true)
    end

    def self.respond(text, error: false)
      MCP::Tool::Response.new([{ type: 'text', text: text }], error: error)
    end
    private_class_method :respond
  end
end
