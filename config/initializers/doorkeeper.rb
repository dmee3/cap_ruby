# frozen_string_literal: true

# OAuth for the MCP endpoint (McpController). The only client is Claude, which
# registers itself through Oauth::RegistrationsController.
Doorkeeper.configure do
  orm :active_record
  base_controller 'ApplicationController'

  # Also runs on the consent form's POST, so it's the one gate on who can connect.
  resource_owner_authenticator do
    authenticate_user!
    render(:not_allowed, status: :forbidden) if current_user.conflict_season_ids.empty?
    current_user
  end

  default_scopes :'conflicts:read'
  enforce_configured_scopes

  grant_flows %w[authorization_code]
  force_pkce
  pkce_code_challenge_methods %w[S256]

  # McpController re-checks the person's role on every call, so these only bound
  # how long a leaked token is useful. Oauth::TokensController limits the refresh token.
  access_token_expires_in 1.hour
  use_refresh_token
  hash_token_secrets

  access_token_methods :from_bearer_authorization
  allow_token_introspection false
end

Rails.application.config.to_prepare do
  Doorkeeper::AuthorizationsController.layout 'auth'
end
