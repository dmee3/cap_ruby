# frozen_string_literal: true

module McpHelpers
  CLAUDE_CALLBACK = 'https://claude.ai/api/mcp/auth_callback'
  CODE_VERIFIER = 'a-code-verifier-that-is-comfortably-over-43-characters-long'

  def register_claude(redirect_uris: [CLAUDE_CALLBACK])
    post '/oauth/register', params: { client_name: 'Claude', redirect_uris: redirect_uris }, as: :json
    response.parsed_body['client_id']
  end

  def authorize_params(client_id, **overrides)
    {
      client_id: client_id,
      redirect_uri: CLAUDE_CALLBACK,
      response_type: 'code',
      scope: 'conflicts:read',
      state: 'some-state',
      code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest(CODE_VERIFIER), padding: false),
      code_challenge_method: 'S256',
      resource: 'http://www.example.com/mcp'
    }.merge(overrides).compact
  end

  def exchange_code(client_id, code, **overrides)
    post '/oauth/token', params: {
      grant_type: 'authorization_code', client_id: client_id, code: code,
      redirect_uri: CLAUDE_CALLBACK, code_verifier: CODE_VERIFIER
    }.merge(overrides).compact
    response.parsed_body
  end

  def code_from_redirect
    Rack::Utils.parse_query(URI(response.location).query)['code']
  end

  # Signs in and approves Claude the way a browser would.
  def connect_claude(user)
    sign_in user
    client_id = register_claude
    post '/oauth/authorize', params: authorize_params(client_id)
    tokens = exchange_code(client_id, code_from_redirect)
    sign_out user
    tokens
  end

  def mcp_request(method, params = {}, token: nil)
    headers = { 'Accept' => 'application/json, text/event-stream', 'MCP-Protocol-Version' => '2025-11-25' }
    headers['Authorization'] = "Bearer #{token}" if token
    post '/mcp', params: { jsonrpc: '2.0', id: 1, method: method, params: params }, headers: headers, as: :json
    response.parsed_body
  end
end

RSpec.configure do |config|
  config.include McpHelpers, type: :request
end
