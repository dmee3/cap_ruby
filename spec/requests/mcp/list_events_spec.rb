# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'MCP list_events', type: :request do
  let(:season) { create(:season, year: '2027') }
  let(:coordinator) { create(:user) }
  let(:token) { connect_claude(coordinator)['access_token'] }

  before { create(:seasons_user, user: coordinator, season: season, role: 'coordinator') }

  def event(name, start_at, end_at, season: self.season)
    create(:event, season: season, name: name,
                   start_date: Time.zone.parse(start_at), end_date: Time.zone.parse(end_at))
  end

  def list_events(**arguments)
    arguments = { season: '2027' }.merge(arguments).compact
    mcp_request('tools/call', { name: 'list_events', arguments: arguments }, token: token)['result']
  end

  def calendar(**arguments)
    JSON.parse(list_events(**arguments)['content'].first['text'])
  end

  def names(**arguments)
    calendar(**arguments)['events'].pluck('name')
  end

  it 'returns the season, its time zone and each event with a name, start and end, in date order' do
    event('Regional', '2027-03-06 08:00', '2027-03-06 22:00')
    event('Camp', '2027-01-15 18:00', '2027-01-17 17:00')

    expect(calendar).to eq(
      'season' => '2027',
      'time_zone' => 'America/New_York',
      'events' => [
        { 'name' => 'Camp', 'start' => '2027-01-15T18:00:00-05:00', 'end' => '2027-01-17T17:00:00-05:00' },
        { 'name' => 'Regional', 'start' => '2027-03-06T08:00:00-05:00', 'end' => '2027-03-06T22:00:00-05:00' }
      ]
    )
  end

  it 'covers only the season asked about' do
    event('Mine', '2027-01-16 09:00', '2027-01-16 17:00')
    event('Last year', '2026-01-17 09:00', '2026-01-17 17:00', season: create(:season, year: '2026'))

    expect(names).to eq(['Mine'])
  end

  describe 'narrowing by date' do
    before do
      event('December', '2026-12-12 09:00', '2026-12-12 17:00')
      event('Camp', '2027-01-15 18:00', '2027-01-17 17:00')
      event('February', '2027-02-06 09:00', '2027-02-06 17:00')
    end

    it 'keeps every event overlapping the days given, in Eastern time' do
      expect(names(from: '2027-01-17', to: '2027-02-06')).to eq(%w[Camp February])
      expect(names(from: '2026-12-13', to: '2027-01-15')).to eq(['Camp'])
    end

    it 'takes either end alone' do
      expect(names(from: '2027-01-16')).to eq(%w[Camp February])
      expect(names(to: '2027-01-15')).to eq(%w[December Camp])
    end

    it 'returns the whole season with neither' do
      expect(names).to eq(%w[December Camp February])
    end
  end

  it 'refuses a season the person does not run, the same way as one that does not exist' do
    other = create(:season, year: '2028')
    create(:seasons_user, user: coordinator, season: other, role: 'member')
    event('Theirs', '2028-01-15 09:00', '2028-01-15 17:00', season: other)

    results = %w[2028 1999].map { |year| list_events(season: year) }

    expect(results.uniq).to contain_exactly(
      include('isError' => true, 'content' => [include('text' => 'No such season. Available: 2027')])
    )
  end

  it 'opens every season the person is an admin or coordinator of' do
    other = create(:season, year: '2026')
    create(:seasons_user, user: coordinator, season: other, role: 'admin')
    event('Old camp', '2026-01-16 09:00', '2026-01-16 17:00', season: other)

    expect(names(season: '2026')).to eq(['Old camp'])
  end

  {
    'backwards' => { from: '2027-02-01', to: '2027-01-01' },
    'not a date' => { from: 'saturday' },
    'an impossible date' => { to: '2027-02-30' },
    'missing its season' => { season: nil },
    'for an ensemble' => { ensemble: 'World' }
  }.each do |description, arguments|
    it "explains a request that is #{description}" do
      result = list_events(**arguments)

      expect(result['isError']).to be(true)
      expect(result['content'].first['text']).to be_present
    end
  end

  it 'writes nothing' do
    event('Camp', '2027-01-15 18:00', '2027-01-17 17:00')
    token
    writes = []
    watcher = ->(*, payload) { writes << payload[:sql] if payload[:sql].match?(/\A\s*(INSERT|UPDATE|DELETE)/i) }

    ActiveSupport::Notifications.subscribed(watcher, 'sql.active_record') { list_events }

    expect(writes).to be_empty
  end
end
