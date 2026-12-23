# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'OAuth for the Claude connector', type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:season) { create(:season, year: '2027') }
  let(:coordinator) { person_with('coordinator') }

  def person_with(role)
    create(:user).tap { |user| create(:seasons_user, user: user, season: season, role: role) }
  end

  describe 'discovery' do
    it 'leads from a refused request to the sign-in endpoints' do
      mcp_request('tools/list')
      expect(response).to have_http_status(:unauthorized)
      metadata_url = response.headers['WWW-Authenticate'][/resource_metadata="([^"]+)"/, 1]

      get metadata_url
      resource = response.parsed_body
      expect(resource).to include(
        'resource' => 'http://www.example.com/mcp', 'scopes_supported' => %w[conflicts:read dues:read]
      )

      get "#{resource['authorization_servers'].first}/.well-known/oauth-authorization-server"
      expect(response.parsed_body).to include(
        'issuer' => 'http://www.example.com',
        'authorization_endpoint' => 'http://www.example.com/oauth/authorize',
        'token_endpoint' => 'http://www.example.com/oauth/token',
        'registration_endpoint' => 'http://www.example.com/oauth/register',
        'code_challenge_methods_supported' => ['S256'],
        'token_endpoint_auth_methods_supported' => ['none']
      )
    end

    it 'serves the same resource document without the path on the end' do
      get '/.well-known/oauth-protected-resource'

      expect(response.parsed_body['resource']).to eq('http://www.example.com/mcp')
    end
  end

  describe 'registration' do
    it 'gives every caller the same public client' do
      ids = Array.new(2) { register_claude }

      expect(response).to have_http_status(:created)
      expect(response.parsed_body).to include('token_endpoint_auth_method' => 'none')
      expect(response.parsed_body).not_to have_key('client_secret')
      expect(ids.uniq.size).to eq(1)
      expect(Doorkeeper::Application.count).to eq(1)
    end

    [
      ['https://evil.test/callback'],
      ['https://claude.ai/api/mcp/auth_callback', 'https://evil.test/callback'],
      ['https://claude.ai/api/mcp/auth_callback/../evil'],
      [],
      nil,
      'https://claude.ai/api/mcp/auth_callback'
    ].each do |redirect_uris|
      it "refuses to send people to #{redirect_uris.inspect}" do
        register_claude(redirect_uris: redirect_uris)

        expect(response).to have_http_status(:bad_request)
        expect(response.parsed_body['error']).to eq('invalid_redirect_uri')
        expect(Doorkeeper::Application.count).to eq(0)
      end
    end
  end

  describe 'approval' do
    let(:client_id) { register_claude }

    it 'sends someone to log in, then back to where they were' do
      coordinator.update!(password: 'correct-horse')
      path = "/oauth/authorize?#{authorize_params(client_id).to_query}"

      get path
      expect(response).to redirect_to('/login')

      post '/login', params: { user: { email: coordinator.email, password: 'correct-horse' } }
      expect(response).to redirect_to(path)
    end

    %w[admin coordinator].each do |role|
      it "asks #{role}s before connecting anything" do
        sign_in person_with(role)

        get '/oauth/authorize', params: authorize_params(client_id)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include('Connect Claude?')
        expect(Doorkeeper::AccessGrant.count).to eq(0)
      end
    end

    %w[member staff removed].each do |role|
      it "turns #{role}s away" do
        user = person_with(role)
        # Someone removed everywhere can't log in at all, so give them somewhere to be.
        create(:seasons_user, user: user, season: create(:season, year: '2026'), role: 'member')
        sign_in user

        %i[get post].each do |verb|
          public_send(verb, '/oauth/authorize', params: authorize_params(client_id))

          expect(response).to have_http_status(:forbidden)
        end
        expect(Doorkeeper::AccessGrant.count).to eq(0)
      end
    end

    it 'lets someone say no' do
      sign_in coordinator

      delete '/oauth/authorize', params: authorize_params(client_id)

      expect(response.location).to start_with("#{McpHelpers::CLAUDE_CALLBACK}?error=access_denied")
    end

    {
      'without PKCE' => { code_challenge: nil, code_challenge_method: nil },
      'with plain PKCE' => { code_challenge_method: 'plain' },
      'for a callback that is not Claude' => { redirect_uri: 'https://evil.test/callback' },
      'for a scope that does not exist' => { scope: 'conflicts:write' }
    }.each do |description, overrides|
      it "refuses a request #{description}" do
        sign_in coordinator

        post '/oauth/authorize', params: authorize_params(client_id, **overrides)

        expect(Doorkeeper::AccessGrant.count).to eq(0)
        expect(response.location.to_s).not_to include('evil.test')
      end
    end
  end

  describe 'tokens' do
    it 'are only issued to whoever holds the PKCE verifier' do
      sign_in coordinator
      client_id = register_claude
      post '/oauth/authorize', params: authorize_params(client_id)

      refusal = exchange_code(client_id, code_from_redirect, code_verifier: 'x' * 50)

      expect(refusal).to include('error' => 'invalid_grant')
    end

    it 'are not stored in a form anyone could use' do
      tokens = connect_claude(coordinator)

      row = Doorkeeper::AccessToken.sole
      expect(row.attributes.values).not_to include(tokens['access_token'], tokens['refresh_token'])
    end

    it 'can be refreshed, which retires the old ones' do
      first = connect_claude(coordinator)
      refresh = { grant_type: 'refresh_token', client_id: 'claude', refresh_token: first['refresh_token'] }

      post '/oauth/token', params: refresh
      second = response.parsed_body
      mcp_request('tools/list', token: second['access_token'])
      expect(response).to have_http_status(:ok)

      post '/oauth/token', params: refresh
      expect(response.parsed_body['error']).to eq('invalid_grant')
      mcp_request('tools/list', token: first['access_token'])
      expect(response).to have_http_status(:unauthorized)
    end

    it 'need a fresh sign-in after 90 days, however often they are refreshed' do
      tokens = connect_claude(coordinator)
      refresh = lambda do
        post '/oauth/token',
             params: { grant_type: 'refresh_token', client_id: 'claude', refresh_token: tokens['refresh_token'] }
        tokens = response.parsed_body
      end

      [40, 80, 89].each do |days|
        travel_to(days.days.from_now) { refresh.call }
        expect(response).to have_http_status(:ok)
      end

      travel_to(91.days.from_now) { refresh.call }
      expect(tokens['error']).to eq('invalid_grant')
    end

    it 'stop working when the person changes their password' do
      tokens = connect_claude(coordinator)
      coordinator.update!(password: 'a-brand-new-password')

      mcp_request('tools/list', token: tokens['access_token'])
      expect(response).to have_http_status(:unauthorized)

      post '/oauth/token',
           params: { grant_type: 'refresh_token', client_id: 'claude', refresh_token: tokens['refresh_token'] }
      expect(response.parsed_body['error']).to eq('invalid_grant')
    end

    it 'cannot be had without a person approving' do
      register_claude
      post '/oauth/token', params: { grant_type: 'client_credentials', client_id: 'claude' }

      expect(response.parsed_body).not_to have_key('access_token')
    end
  end
end
