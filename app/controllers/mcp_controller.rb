# frozen_string_literal: true

# The MCP server behind Claude's custom connector. Setup is in README.md, under
# "Claude connector". Keep every tool here read-only.
#
# Not an ApplicationController: only an OAuth token gets in, never a session cookie.
class McpController < ActionController::API
  before_action :no_store
  before_action :authorize_token!
  before_action :require_conflict_access!

  def handle
    status, headers, body = transport.handle_request(request)
    response.headers.merge!(headers.except('cache-control'))
    self.status = status
    self.response_body = body
  end

  private

  def authorize_token!
    doorkeeper_authorize!
    return unless performed?

    # Where Claude finds out how to sign someone in, or to sign them in again.
    response.headers['WWW-Authenticate'] =
      "#{response.headers['WWW-Authenticate']}, resource_metadata=\"#{oauth_protected_resource_url}\""
  end

  # Checked on every call rather than only at sign-in, so taking away someone's
  # role, or deleting them, cuts Claude off straight away.
  def require_conflict_access!
    @user = User.find_by(id: doorkeeper_token.resource_owner_id)
    @season_ids = @user&.conflict_season_ids
    return if @season_ids.present?

    render(json: { error: 'Only admins and coordinators can use this.' }, status: :forbidden)
  end

  def transport
    MCP::Server::Transports::StreamableHTTPTransport.new(
      server,
      stateless: true,
      enable_json_response: true,
      serve_subscriptions_listen: false,
      # Both checks stop a web page from borrowing a browser's ambient access.
      # There is none to borrow here: every request needs a bearer token.
      allowed_hosts: [request.host],
      allowed_origins: :any
    )
  end

  def server
    MCP::Server.new(
      name: 'cap-city-percussion',
      title: 'Cap City Percussion',
      version: '1.0.0',
      tools: [
        McpTools::ListAbsences, McpTools::ListRoster, McpTools::ListDues, McpTools::ListStaff,
        McpTools::ListFundraiserProgress
      ],
      capabilities: { tools: {} },
      server_context: {
        season_ids: @season_ids,
        admin_season_ids: @user.admin_season_ids,
        scopes: doorkeeper_token.scopes.to_a
      },
      # The library turns a crash into a JSON-RPC error and otherwise says nothing.
      configuration: MCP::Configuration.new(exception_reporter: ->(error, _context) { Rollbar.error(error) })
    )
  end
end
