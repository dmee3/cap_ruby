# frozen_string_literal: true

module McpTools
  class ListDues < MCP::Tool
    # Sign-ins approved before this tool existed don't carry it, and keep working without it.
    SCOPE = 'dues:read'
    NOT_APPROVED = 'This sign-in was not approved to see dues. An admin can allow it by removing the Cap City ' \
                   'connector in Claude, adding it again and approving dues on the members site.'

    tool_name 'list_dues'
    title 'List dues'
    description <<~TEXT.squish
      Lists where each marching member of Cap City Percussion stands on dues in one season, as of today in
      Eastern time. All amounts are whole US cents: divide by 100 for dollars. due_to_date_cents is what the
      member's payment schedule says they should have paid by today, paid_cents what they have paid,
      balance_cents paid minus due to date (negative means behind, positive means ahead), total_dues_cents the
      whole season's dues, and next_payment the next date after today with an amount still to pay. A member with
      no payment schedule yet has a null total_dues_cents and can't be called current or behind, so say so.
      totals adds up the members listed. Individual payments, how they were made and any notes are never
      included. Only admins can use this, for the seasons they are an admin of. A season is named for the year it
      ends: 2027 runs from fall 2026 to spring 2027. Asking for any other season returns an error listing the ones
      that are available.
    TEXT

    input_schema(
      properties: {
        season: { type: 'string', description: 'The year the season ends, like 2027' },
        ensemble: {
          type: 'string',
          enum: SeasonsUser::ENSEMBLES,
          description: 'Only members of this ensemble. Leave out for both.'
        },
        behind_only: { type: 'boolean', description: 'Only members who are behind. Leave out for everyone.' }
      },
      required: %w[season],
      additionalProperties: false
    )

    annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

    def self.call(season:, server_context:, ensemble: nil, behind_only: false)
      return respond(NOT_APPROVED, error: true) unless server_context.fetch(:scopes).include?(SCOPE)

      season_ids = server_context.fetch(:admin_season_ids)
      report = AgentDues.new(season: season, ensemble: ensemble, behind_only: behind_only, season_ids: season_ids)
      respond(report.to_json)
    rescue AgentDues::UnknownSeason => e
      respond(e.message, error: true)
    end

    def self.respond(text, error: false)
      MCP::Tool::Response.new([{ type: 'text', text: text }], error: error)
    end
    private_class_method :respond
  end
end
