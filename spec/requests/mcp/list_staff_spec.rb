# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'MCP list_staff', type: :request do
  let(:season) { create(:season, year: '2027') }
  let(:coordinator) { create(:user, first_name: 'Cora', last_name: 'X') }
  let(:token) { connect_claude(coordinator)['access_token'] }

  before do
    create(:seasons_user, user: coordinator, season: season, role: 'coordinator', ensemble: nil, section: nil)
  end

  def list_staff(**arguments)
    mcp_request('tools/call', { name: 'list_staff', arguments: arguments }, token: token)['result']
  end

  def staff(**arguments)
    JSON.parse(list_staff(season: '2027', **arguments)['content'].first['text'])
  end

  def add(name, season: self.season, **attrs)
    create(:user, first_name: name, last_name: 'X', phone: '614-555-0100', inventory_access: true).tap do |user|
      create(:seasons_user, user: user, season: season, role: 'staff', ensemble: 'World', section: 'Snare', **attrs)
    end
  end

  it 'returns a name, role, ensemble and section for each staff member and nothing else' do
    tech = add('Tess')
    add('Ada', role: 'admin', ensemble: 'CC2', section: 'Metals')
    add('Viv', ensemble: nil, section: nil)

    expect(staff).to eq(
      'season' => '2027',
      'staff' => [
        { 'name' => 'Ada X', 'role' => 'admin', 'ensemble' => 'CC2', 'section' => 'Metals' },
        { 'name' => 'Cora X', 'role' => 'coordinator', 'ensemble' => nil, 'section' => nil },
        { 'name' => 'Tess X', 'role' => 'staff', 'ensemble' => 'World', 'section' => 'Snare' },
        { 'name' => 'Viv X', 'role' => 'staff', 'ensemble' => nil, 'section' => nil }
      ]
    )
    expect(response.body).not_to include(tech.email)
    expect(response.body).not_to include('614-555-0100')
    expect(response.body).not_to include('inventory')
  end

  it 'leaves out marching members, people removed from the season and deleted accounts' do
    add('Marcher', role: 'member')
    add('Gone', role: 'removed')
    add('Deleted').update_columns(deleted_at: Time.current)

    expect(staff['staff'].pluck('name')).to eq(['Cora X'])
  end

  it 'narrows to one ensemble, dropping staff who have none' do
    add('Wes')
    add('Cece', ensemble: 'CC2')
    add('Viv', ensemble: nil)

    expect(staff(ensemble: 'CC2')['staff'].pluck('name')).to eq(['Cece X'])
  end

  it 'uses the role, ensemble and section from the season asked about' do
    user = add('Wes')
    create(:seasons_user, user: user, season: create(:season, year: '2026'), role: 'member',
                          ensemble: 'CC2', section: 'Tenors')

    expect(staff['staff']).to include({ 'name' => 'Wes X', 'role' => 'staff', 'ensemble' => 'World',
                                        'section' => 'Snare' })
  end

  it 'refuses a season the person does not run, the same way as one that does not exist' do
    other = create(:season, year: '2028')
    create(:seasons_user, user: coordinator, season: other, role: 'staff')
    add('Theirs', season: other)

    results = %w[2028 1999].map { |year| list_staff(season: year) }

    expect(results.uniq).to contain_exactly(
      include('isError' => true, 'content' => [include('text' => 'No such season. Available: 2027')])
    )
  end

  {
    'without a season' => {},
    'for an unknown ensemble' => { season: '2027', ensemble: 'CC3' }
  }.each do |description, arguments|
    it "explains a request #{description}" do
      result = list_staff(**arguments)

      expect(result['isError']).to be(true)
      expect(result['content'].first['text']).to be_present
    end
  end

  it 'writes nothing' do
    add('Wes')
    token
    writes = []
    watcher = ->(*, payload) { writes << payload[:sql] if payload[:sql].match?(/\A\s*(INSERT|UPDATE|DELETE)/i) }

    ActiveSupport::Notifications.subscribed(watcher, 'sql.active_record') { list_staff(season: '2027') }

    expect(writes).to be_empty
  end
end
