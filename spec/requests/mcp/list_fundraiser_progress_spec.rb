# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'MCP list_fundraiser_progress', type: :request do
  let(:season) { create(:season, year: '2027') }
  let(:admin) { create(:user) }
  let(:token) { connect_claude(admin)['access_token'] }

  before { create(:seasons_user, user: admin, season: season, role: 'admin') }

  def list_fundraiser_progress(token: self.token, **arguments)
    arguments = { season: '2027' }.merge(arguments).compact
    mcp_request('tools/call', { name: 'list_fundraiser_progress', arguments: arguments }, token: token)['result']
  end

  def progress(**arguments)
    JSON.parse(list_fundraiser_progress(**arguments)['content'].first['text'])
  end

  def add(name, season: self.season, **attrs)
    create(:user, first_name: name, last_name: 'X', phone: '614-555-0100').tap do |user|
      create(:seasons_user, user: user, season: season, ensemble: 'World', section: 'Snare', **attrs)
    end
  end

  def sponsor(user, *dates, season: self.season)
    fundraiser = Calendar::Fundraiser.create!(user: user, season: season)
    dates.each do |date|
      Calendar::Donation.create!(
        user: user, fundraiser: fundraiser, season_id: season.id, donation_date: date, amount: date * 100,
        donor_name: 'The Sokol Family', notes: 'Stripe: pi_secret_intent'
      )
    end
  end

  it 'returns each performer with dates claimed, dollars raised and whether they finished, and nothing else' do
    sponsor(add('Wes'), *(1..Fundraiser::TOTAL_DATES))
    sponsor(add('Cece', ensemble: 'CC2', section: 'Metals'), 3, 17)
    add('Nia')

    expect(progress).to eq(
      'season' => '2027',
      'fundraiser_enabled' => true,
      'totals' => { 'performers' => 3, 'complete' => 1, 'raised' => 516 },
      'performers' => [
        { 'name' => 'Cece X', 'ensemble' => 'CC2', 'dates_claimed' => 2, 'raised' => 20, 'complete' => false },
        { 'name' => 'Nia X', 'ensemble' => 'World', 'dates_claimed' => 0, 'raised' => 0, 'complete' => false },
        { 'name' => 'Wes X', 'ensemble' => 'World', 'dates_claimed' => 31, 'raised' => 496, 'complete' => true }
      ]
    )
  end

  it "never passes on donors, their notes, or a performer's contact details or public link" do
    performer = add('Wes')
    sponsor(performer, 3)

    list_fundraiser_progress

    expect(response.body).not_to include('Sokol')
    expect(response.body).not_to include('pi_secret_intent')
    expect(response.body).not_to include(performer.email)
    expect(response.body).not_to include('614-555-0100')
    expect(response.body).not_to include(performer.reload.public_token)
  end

  it "agrees with the public picker on each performer's progress" do
    sponsor(add('Wes'), *(1..Fundraiser::TOTAL_DATES))
    sponsor(add('Cece', ensemble: 'CC2'), 3, 17)
    add('Nia')

    picker = Fundraiser::PerformerQuery.call(season_id: season.id).to_h do |row|
      [row[:name], [row[:claimed_count], row[:raised_cents] / 100, row[:complete]]]
    end
    ours = progress['performers'].to_h do |row|
      [row['name'], [row['dates_claimed'], row['raised'], row['complete']]]
    end

    expect(ours).to eq(picker)
  end

  it "says when the season's fundraiser is switched off" do
    season.update!(calendar_fundraiser_enabled: false)

    expect(progress).to include('fundraiser_enabled' => false)
  end

  it 'can be narrowed to one ensemble, totals included' do
    sponsor(add('Wes'), *(1..Fundraiser::TOTAL_DATES))
    sponsor(add('Cece', ensemble: 'CC2'), 3, 17)

    result = progress(ensemble: 'CC2')

    expect(result['performers'].pluck('name')).to eq(['Cece X'])
    expect(result['totals']).to eq('performers' => 1, 'complete' => 0, 'raised' => 20)
  end

  it 'leaves out staff, people removed from the season and deleted accounts' do
    %w[staff coordinator admin removed].each { |role| sponsor(add(role, role: role), 5) }
    add('Deleted').update_columns(deleted_at: Time.current)

    expect(progress).to include('performers' => [], 'totals' => { 'performers' => 0, 'complete' => 0, 'raised' => 0 })
  end

  it 'counts only donations made in the season asked about' do
    performer = add('Wes')
    sponsor(performer, 3)
    sponsor(performer, 10, season: create(:season, year: '2026'))

    expect(progress['performers']).to contain_exactly(include('dates_claimed' => 1, 'raised' => 3))
  end

  it 'writes nothing' do
    sponsor(add('Wes'), 3)
    add('Nia')
    token
    writes = []
    watcher = ->(*, payload) { writes << payload[:sql] if payload[:sql].match?(/\A\s*(INSERT|UPDATE|DELETE)/i) }

    ActiveSupport::Notifications.subscribed(watcher, 'sql.active_record') { list_fundraiser_progress }

    expect(writes).to be_empty
  end

  describe 'whose seasons' do
    def refusals(*years, token: self.token)
      years.map { |year| list_fundraiser_progress(season: year, token: token) }.uniq
    end

    it 'refuses a season the person only coordinates, the same way as one that does not exist' do
      coordinated = create(:season, year: '2028')
      create(:seasons_user, user: admin, season: coordinated, role: 'coordinator')
      sponsor(add('Theirs', season: coordinated), 3, season: coordinated)

      expect(refusals('2028', '1999')).to contain_exactly(
        include('isError' => true, 'content' => [include('text' => 'No such season. Available: 2027')])
      )
    end

    it 'refuses a coordinator, who never sees the fundraiser in the app' do
      coordinator = create(:user)
      create(:seasons_user, user: coordinator, season: season, role: 'coordinator')
      sponsor(add('Wes'), 3)

      result = list_fundraiser_progress(token: connect_claude(coordinator)['access_token'])

      expect(result).to include('isError' => true, 'content' => [include('text' => 'No such season. Available: none')])
      expect(response.body).not_to include('Wes X')
    end

    it 'stops answering for a season once the person is no longer its admin' do
      token
      admin.seasons_users.sole.update!(role: 'coordinator')

      expect(list_fundraiser_progress).to include('isError' => true)
    end
  end

  {
    'for an unknown ensemble' => { ensemble: 'CC3' },
    'without a season' => { season: nil }
  }.each do |description, arguments|
    it "explains a request #{description}" do
      result = list_fundraiser_progress(**arguments)

      expect(result['isError']).to be(true)
      expect(result['content'].first['text']).to be_present
    end
  end
end
