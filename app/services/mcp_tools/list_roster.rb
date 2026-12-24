# frozen_string_literal: true

module McpTools
  class ListRoster < MCP::Tool
    tool_name 'list_roster'
    title 'List roster'
    description <<~TEXT.squish
      Lists the members of Cap City Percussion for one season, each with a name, ensemble and section. Only
      marching members: staff, coordinators, admins and anyone removed from the season are left out. list_staff
      lists the staff, and list_absences can include them. A season is named for the year it ends: 2027 runs from
      fall 2026 to spring 2027. Only seasons the connected person runs are available; asking for any other returns
      an error listing the ones that are.
    TEXT

    input_schema(
      properties: {
        season: { type: 'string', description: 'The year the season ends, like 2027' },
        ensemble: {
          type: 'string',
          enum: SeasonsUser::ENSEMBLES,
          description: 'Only members of this ensemble. Leave out for both.'
        }
      },
      required: %w[season],
      additionalProperties: false
    )

    annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

    def self.call(season:, server_context:, ensemble: nil)
      # fetch, because nil here would mean every season.
      season_ids = server_context.fetch(:season_ids)
      respond(AgentRoster.new(season: season, ensemble: ensemble, season_ids: season_ids).to_json)
    rescue AgentRoster::UnknownSeason => e
      respond(e.message, error: true)
    end

    def self.respond(text, error: false)
      MCP::Tool::Response.new([{ type: 'text', text: text }], error: error)
    end
    private_class_method :respond
  end
end
