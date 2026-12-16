# frozen_string_literal: true

module Oauth
  # Dynamic client registration (RFC 7591), which is how Claude introduces itself
  # when someone adds the connector. Anyone can call this, so it can only ever
  # hand out one client, and that client can only send people back to Claude.
  class RegistrationsController < ActionController::API
    CLIENT_ID = 'claude'
    CALLBACK = 'https://claude.ai/api/mcp/auth_callback'

    def create
      unless params[:redirect_uris] == [CALLBACK]
        return render(
          json: { error: 'invalid_redirect_uri', error_description: "redirect_uris must be [\"#{CALLBACK}\"]" },
          status: :bad_request
        )
      end

      render(json: registration(claude), status: :created)
    end

    private

    def claude
      Doorkeeper::Application.find_or_create_by!(uid: CLIENT_ID) do |application|
        application.name = 'Claude'
        application.redirect_uri = CALLBACK
        application.confidential = false
      end
    end

    def registration(application)
      {
        client_id: application.uid,
        client_name: application.name,
        redirect_uris: [CALLBACK],
        grant_types: %w[authorization_code refresh_token],
        response_types: %w[code],
        token_endpoint_auth_method: 'none',
        scope: Doorkeeper.config.scopes.to_s
      }
    end
  end
end
