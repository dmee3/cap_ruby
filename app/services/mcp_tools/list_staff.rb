# frozen_string_literal: true

module McpTools
  class ListStaff < MCP::Tool
    tool_name 'list_staff'
    title 'List staff'
    description <<~TEXT.squish
      Lists the staff of Cap City Percussion for one season: everyone whose role that season is staff, coordinator
      or admin, each with a name, role, ensemble and section. Staff are usually not tied to an ensemble or section
      on the site, so expect both to be blank, and don't read a blank as unassigned or missing. An ensemble filter
      leaves out everyone with no ensemble and so usually returns nobody: leave it off, and don't use it to work out
      who covers an ensemble. Marching members and
      anyone removed from the season are left out; list_roster lists the members. A season is named for the year it
      ends: 2027 runs from fall 2026 to spring 2027. Only seasons the connected person runs are available; asking
      for any other returns an error listing the ones that are.
    TEXT

    input_schema(
      properties: {
        season: { type: 'string', description: 'The year the season ends, like 2027' },
        ensemble: {
          type: 'string',
          enum: SeasonsUser::ENSEMBLES,
          description: 'Only staff assigned to this ensemble. Most staff have none, so this usually returns ' \
                       'nobody; leave it out.'
        }
      },
      required: %w[season],
      additionalProperties: false
    )

    annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

    def self.call(season:, server_context:, ensemble: nil)
      # fetch, because nil here would mean every season.
      season_ids = server_context.fetch(:season_ids)
      respond(AgentStaff.new(season: season, ensemble: ensemble, season_ids: season_ids).to_json)
    rescue AgentStaff::UnknownSeason => e
      respond(e.message, error: true)
    end

    def self.respond(text, error: false)
      MCP::Tool::Response.new([{ type: 'text', text: text }], error: error)
    end
    private_class_method :respond
  end
end
