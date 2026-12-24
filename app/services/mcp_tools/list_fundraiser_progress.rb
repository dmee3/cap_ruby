# frozen_string_literal: true

module McpTools
  class ListFundraiserProgress < MCP::Tool
    tool_name 'list_fundraiser_progress'
    title 'List fundraiser progress'
    description <<~TEXT.squish
      Shows how far each Cap City Percussion member has got with one season's calendar fundraiser, so you can say
      who has finished, who is close and who hasn't started. Each performer has #{Fundraiser::TOTAL_DATES} dates
      for donors to sponsor, each once, and a date's donation is its number in dollars, so a finished calendar
      raises $#{Fundraiser::COMPLETE_DOLLARS}. Each performer has a name, ensemble, dates_claimed (out of
      #{Fundraiser::TOTAL_DATES}), raised (whole dollars) and complete. Totals cover the performers listed.
      fundraiser_enabled says whether the season's fundraiser is switched on. Donors are never included. Only
      marching members are listed. A season is named for the year it ends: 2027 runs from fall 2026 to spring
      2027. Only seasons the connected person is an admin of are available, not ones they coordinate; asking for
      any other returns an error listing the ones that are.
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
      # Admin seasons only: in the app, coordinators never see the fundraiser overview.
      season_ids = server_context.fetch(:admin_season_ids)
      respond(AgentFundraiser.new(season: season, ensemble: ensemble, season_ids: season_ids).to_json)
    rescue AgentFundraiser::UnknownSeason => e
      respond(e.message, error: true)
    end

    def self.respond(text, error: false)
      MCP::Tool::Response.new([{ type: 'text', text: text }], error: error)
    end
    private_class_method :respond
  end
end
