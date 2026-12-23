# frozen_string_literal: true

# OAuth for the MCP endpoint (McpController). The only client is Claude, which
# registers itself through Oauth::RegistrationsController.
Doorkeeper.configure do
  orm :active_record
  base_controller 'ApplicationController'

  # Also runs on the consent form's POST, so it's the one gate on who can connect.
  # It refuses dues to anyone who isn't an admin: the form never asks them, and a
  # hand-made request for it would start working the day they became one.
  resource_owner_authenticator do
    authenticate_user!
    if current_user.conflict_season_ids.empty?
      render(:not_allowed, status: :forbidden)
    elsif request.post? && current_user.admin_season_ids.empty? &&
          Doorkeeper::OAuth::Scopes.from_string(params[:scope].to_s).exists?('dues:read')
      head(:forbidden)
    end
    current_user
  end

  default_scopes :'conflicts:read'
  # Optional, so a sign-in approved before Claude could see dues still can't.
  optional_scopes :'dues:read'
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
