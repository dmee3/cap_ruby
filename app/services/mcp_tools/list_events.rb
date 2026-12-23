# frozen_string_literal: true

module McpTools
  class ListEvents < MCP::Tool
    tool_name 'list_events'
    title 'List events'
    description <<~TEXT.squish
      Lists the events of one Cap City Percussion season, such as rehearsals, camps and competitions, in date
      order, each with a name, start and end in Eastern time. With no dates it covers the whole season; from and to
      narrow it to the events overlapping those days, and either can be given alone. Events belong to both
      ensembles, so there is no ensemble filter. A season is named for the year it ends: 2027 runs from fall 2026
      to spring 2027. Only seasons the connected person runs are available; asking for any other returns an error
      listing the ones that are.
    TEXT

    input_schema(
      properties: {
        season: { type: 'string', description: 'The year the season ends, like 2027' },
        from: { type: 'string', description: 'Only events ending on or after this day, as YYYY-MM-DD' },
        to: { type: 'string', description: 'Only events starting on or before this day, as YYYY-MM-DD' }
      },
      required: %w[season],
      additionalProperties: false
    )

    annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

    def self.call(season:, server_context:, from: nil, to: nil)
      # fetch, because nil here would mean every season.
      season_ids = server_context.fetch(:season_ids)
      respond(AgentEvents.new(season: season, from: from, to: to, season_ids: season_ids).to_json)
    rescue AgentEvents::UnknownSeason, AgentEvents::InvalidRange => e
      respond(e.message, error: true)
    end

    def self.respond(text, error: false)
      MCP::Tool::Response.new([{ type: 'text', text: text }], error: error)
    end
    private_class_method :respond
  end
end
