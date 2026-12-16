# frozen_string_literal: true

module Oauth
  # The two documents Claude reads to work out how to sign someone in.
  class MetadataController < ActionController::API
    # RFC 9728
    def protected_resource
      render(
        json: {
          resource: mcp_url,
          resource_name: 'Cap City Percussion',
          authorization_servers: [request.base_url],
          scopes_supported: scopes,
          bearer_methods_supported: %w[header]
        }
      )
    end

    # RFC 8414
    def authorization_server
      render(
        json: {
          issuer: request.base_url,
          authorization_endpoint: oauth_authorization_url,
          token_endpoint: oauth_token_url,
          revocation_endpoint: oauth_revoke_url,
          registration_endpoint: oauth_register_url,
          scopes_supported: scopes,
          response_types_supported: %w[code],
          grant_types_supported: %w[authorization_code refresh_token],
          code_challenge_methods_supported: %w[S256],
          token_endpoint_auth_methods_supported: %w[none],
          revocation_endpoint_auth_methods_supported: %w[none]
        }
      )
    end

    private

    def scopes
      Doorkeeper.config.scopes.to_a
    end
  end
end
