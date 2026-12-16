# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'MCP server', type: :request do
  let(:season) { create(:season, year: '2027') }
  let(:pending) { create(:conflict_status, name: 'Pending') }
  let(:coordinator) { create(:user) }
  let(:token) { connect_claude(coordinator)['access_token'] }

  before { create(:seasons_user, user: coordinator, season: season, role: 'coordinator') }

  def conflict_for(name, ensemble: 'World', season: self.season, role: 'member')
    user = create(:user, first_name: name, last_name: 'X')
    create(:seasons_user, user: user, season: season, ensemble: ensemble, section: 'Snare', role: role)
    create(
      :conflict,
      user: user, season: season, conflict_status: pending, reason: 'Private reason',
      start_date: Time.zone.parse('2027-01-16 10:00'), end_date: Time.zone.parse('2027-01-16 12:00'),
      skip_future_date_validation: true
    )
  end

  def list_absences(**arguments)
    arguments = { from: '2027-01-16', to: '2027-01-17' }.merge(arguments).compact
    mcp_request('tools/call', { name: 'list_absences', arguments: arguments }, token: token)['result']
  end

  def report(**arguments)
    JSON.parse(list_absences(**arguments)['content'].first['text'])
  end

  def names(**arguments)
    report(**arguments)['conflicts'].map { |conflict| conflict['name'] }
  end

  describe 'the protocol' do
    it 'introduces itself without opening a session' do
      result = mcp_request(
        'initialize',
        { protocolVersion: '2025-11-25', capabilities: {}, clientInfo: { name: 'Claude', version: '1' } },
        token: token
      )['result']

      expect(result['serverInfo']['name']).to eq('cap-city-percussion')
      expect(response.media_type).to eq('application/json')
      expect(response.headers['Mcp-Session-Id']).to be_nil
      expect(response.headers['Cache-Control']).to include('no-store')
    end

    it 'accepts the notification that follows' do
      post '/mcp', params: { jsonrpc: '2.0', method: 'notifications/initialized' },
                   headers: { 'Authorization' => "Bearer #{token}", 'Accept' => 'application/json, text/event-stream' },
                   as: :json

      expect(response).to have_http_status(:accepted)
    end

    it 'has no stream to listen on' do
      get '/mcp', headers: { 'Authorization' => "Bearer #{token}", 'Accept' => 'text/event-stream' }

      expect(response).to have_http_status(:method_not_allowed)
    end

    it 'offers only read-only tools' do
      tools = mcp_request('tools/list', token: token)['result']['tools']

      expect(tools.map { |tool| tool['name'] }).to eq(['list_absences'])
      expect(tools.map { |tool| tool['annotations'] })
        .to all(include('readOnlyHint' => true, 'destructiveHint' => false))
    end
  end

  describe 'list_absences' do
    it 'returns what scheduling needs and nothing private' do
      conflict = conflict_for('Wes')
      create(:event, season: season, name: 'Camp',
                     start_date: Time.zone.parse('2027-01-15 18:00'), end_date: Time.zone.parse('2027-01-16 21:00'))

      expect(report).to include(
        'conflicts' => [{
          'name' => 'Wes X', 'ensemble' => 'World', 'section' => 'Snare',
          'start' => '2027-01-16T10:00:00-05:00', 'end' => '2027-01-16T12:00:00-05:00', 'status' => 'Pending'
        }],
        'events' => [include('name' => 'Camp')]
      )
      expect(response.body).not_to include('Private reason')
      expect(response.body).not_to include(conflict.user.email)
    end

    it 'can be narrowed to one ensemble' do
      conflict_for('Wes')
      conflict_for('Cece', ensemble: 'CC2')

      expect(names).to contain_exactly('Wes X', 'Cece X')
      expect(names(ensemble: 'CC2')).to contain_exactly('Cece X')
    end

    it 'keeps to the seasons the person runs' do
      other = create(:season, year: '2028')
      create(:seasons_user, user: coordinator, season: other, role: 'member')
      conflict_for('Mine')
      conflict_for('Theirs', season: other)
      create(:event, season: other, start_date: Time.zone.parse('2027-01-16 09:00'),
                     end_date: Time.zone.parse('2027-01-16 10:00'))

      expect(names).to contain_exactly('Mine X')
      expect(report['events']).to be_empty
    end

    it 'says which seasons it covers, so an unseen season does not read as nobody absent' do
      other = create(:season, year: '2028')
      create(:seasons_user, user: coordinator, season: other, role: 'member')
      conflict_for('Theirs', season: other)

      expect(report).to include('conflicts' => [], 'seasons' => ['2027'])
    end

    {
      'too long' => { to: '2027-01-30' },
      'backwards' => { to: '2027-01-15' },
      'not a date' => { from: 'saturday' },
      'missing' => { from: nil },
      'for an unknown ensemble' => { ensemble: 'CC3' }
    }.each do |description, arguments|
      it "explains a request that is #{description}" do
        result = list_absences(**arguments)

        expect(result['isError']).to be(true)
        expect(result['content'].first['text']).to be_present
      end
    end

    it 'writes nothing' do
      conflict_for('Wes')
      token
      writes = []
      watcher = ->(*, payload) { writes << payload[:sql] if payload[:sql].match?(/\A\s*(INSERT|UPDATE|DELETE)/i) }

      ActiveSupport::Notifications.subscribed(watcher, 'sql.active_record') { list_absences }

      expect(writes).to be_empty
    end

    it 'reports a crash without telling Claude the details' do
      allow(AgentConflicts).to receive(:new).and_raise('secret internals')
      allow(Rollbar).to receive(:error)

      list_absences

      expect(response.body).not_to include('secret internals')
      expect(Rollbar).to have_received(:error)
    end
  end

  describe 'who gets in' do
    it 'refuses a session cookie, the agent API token and a made-up token' do
      old_token = ENV.fetch('AGENT_API_TOKEN', nil)
      ENV['AGENT_API_TOKEN'] = 'agent-test-token'
      sign_in coordinator

      [nil, 'agent-test-token', 'made-up'].each do |given|
        mcp_request('tools/list', token: given)

        expect(response).to have_http_status(:unauthorized)
        expect(response.headers['WWW-Authenticate']).to start_with('Bearer').and include('resource_metadata=')
      end
    ensure
      ENV['AGENT_API_TOKEN'] = old_token
    end

    it 'refuses an expired token' do
      token
      Doorkeeper::AccessToken.sole.update!(created_at: 2.hours.ago)

      mcp_request('tools/list', token: token)

      expect(response).to have_http_status(:unauthorized)
    end

    it 'cuts off someone who stops being a coordinator' do
      token
      coordinator.seasons_users.sole.update!(role: 'member')

      mcp_request('tools/list', token: token)

      expect(response).to have_http_status(:forbidden)
    end

    it 'cuts off someone whose account is deleted' do
      token
      coordinator.update_columns(deleted_at: Time.current)

      mcp_request('tools/list', token: token)

      expect(response).to have_http_status(:forbidden)
    end
  end
end
