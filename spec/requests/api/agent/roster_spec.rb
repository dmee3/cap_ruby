# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Agent roster API', type: :request do
  around do |example|
    old_token = ENV.fetch('AGENT_API_TOKEN', nil)
    ENV['AGENT_API_TOKEN'] = 'agent-test-token'
    example.run
  ensure
    ENV['AGENT_API_TOKEN'] = old_token
  end

  before do
    user = create(:user, first_name: 'Wes', last_name: 'Hardin')
    create(:seasons_user, user: user, season: create(:season, year: '2027'), ensemble: 'World', section: 'Snare')
  end

  def fetch_roster(season, token: 'agent-test-token')
    get '/api/agent/roster', params: { season: season }, headers: { 'Authorization' => "Bearer #{token}" }
  end

  it 'returns the members of the season' do
    fetch_roster('2027')

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq(
      'season' => '2027',
      'members' => [{ 'name' => 'Wes Hardin', 'ensemble' => 'World', 'section' => 'Snare' }]
    )
  end

  it 'refuses the wrong token' do
    fetch_roster('2027', token: 'wrong')

    expect(response).to have_http_status(:unauthorized)
    expect(response.body).not_to include('Wes')
  end

  ['1999', '', nil, { 'x' => '2027' }].each do |season|
    it "says which seasons there are when asked for #{season.inspect}" do
      fetch_roster(season)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to include('Available: 2027')
    end
  end
end
