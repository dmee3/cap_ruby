# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Agent conflicts API', type: :request do
  let(:token) { 'agent-test-token' }
  let(:configured_token) { token }
  let(:season) { create(:season, year: '2027') }
  let(:pending) { create(:conflict_status, name: 'Pending') }
  let(:member) { member_of(season, first_name: 'Wes', last_name: 'Hardin') }
  let(:body) { response.parsed_body }

  around do |example|
    old_token = ENV.fetch('AGENT_API_TOKEN', nil)
    ENV['AGENT_API_TOKEN'] = configured_token
    example.run
  ensure
    ENV['AGENT_API_TOKEN'] = old_token
  end

  def member_of(season, ensemble: 'World', section: 'Snare', role: 'member', **user_attrs)
    create(:user, **user_attrs).tap do |user|
      create(:seasons_user, user: user, season: season, ensemble: ensemble, section: section, role: role)
    end
  end

  def conflict_for(user, from, till, season: self.season, status: pending)
    create(
      :conflict,
      user: user, season: season, conflict_status: status, reason: 'Private reason',
      start_date: Time.zone.parse(from), end_date: Time.zone.parse(till),
      skip_future_date_validation: true
    )
  end

  # Sat 16 and Sun 17 January 2027
  def fetch_conflicts(from: '2027-01-16', to: '2027-01-17', authorization: "Bearer #{token}")
    get '/api/agent/conflicts', params: { from: from, to: to }, headers: { 'Authorization' => authorization }.compact
  end

  def names
    body['conflicts'].map { |conflict| conflict['name'] }
  end

  describe 'authentication' do
    before { conflict_for(member, '2027-01-16 10:00', '2027-01-16 12:00') }

    it 'refuses a request with no token' do
      fetch_conflicts(authorization: nil)

      expect(response).to have_http_status(:unauthorized)
      expect(response.body).not_to include('Wes')
    end

    it 'refuses the wrong token' do
      fetch_conflicts(authorization: 'Bearer agent-test-nekot')

      expect(response).to have_http_status(:unauthorized)
      expect(response.body).not_to include('Wes')
    end

    it 'does not accept a signed-in admin in place of a token' do
      sign_in_as_admin(season: season)

      fetch_conflicts(authorization: nil)

      expect(response).to have_http_status(:unauthorized)
    end

    [nil, '', ' '].each do |blank|
      context "when the server's token is #{blank.inspect}" do
        let(:configured_token) { blank }

        it 'refuses everything, including a matching blank token' do
          ["Bearer #{token}", "Bearer #{blank}", nil].each do |authorization|
            fetch_conflicts(authorization: authorization)

            expect(response).to have_http_status(:unauthorized)
          end
        end
      end
    end
  end

  describe 'what a conflict carries' do
    it 'returns only what scheduling needs' do
      member.update!(phone: '614-555-0100')
      conflict_for(member, '2027-01-16 10:00', '2027-01-16 12:00')

      fetch_conflicts

      expect(response).to have_http_status(:ok)
      expect(body['conflicts']).to eq(
        [{
          'name' => 'Wes Hardin',
          'ensemble' => 'World',
          'section' => 'Snare',
          'start' => '2027-01-16T10:00:00-05:00',
          'end' => '2027-01-16T12:00:00-05:00',
          'status' => 'Pending'
        }]
      )
      expect(response.body).not_to include('Private reason')
      expect(response.body).not_to include(member.email)
      expect(response.body).not_to include('614-555-0100')
      expect(body['note']).to include('Reasons are deliberately omitted')
    end

    it 'includes every status, labelled' do
      statuses = %w[Pending Approved Denied Resolved]
      statuses.each do |name|
        conflict_for(member, '2027-01-16 10:00', '2027-01-16 12:00', status: create(:conflict_status, name: name))
      end

      fetch_conflicts

      expect(body['conflicts'].map { |conflict| conflict['status'] }).to match_array(statuses)
    end
  end

  describe 'the date range' do
    it 'includes anything overlapping either edge, and nothing beyond them' do
      {
        'Before' => ['2027-01-15 18:00', '2027-01-15 23:59'],
        'IntoStart' => ['2027-01-14 18:00', '2027-01-16 00:30'],
        'PastEnd' => ['2027-01-17 23:30', '2027-01-19 12:00'],
        'Spanning' => ['2027-01-10 09:00', '2027-01-25 17:00'],
        'After' => ['2027-01-18 00:00', '2027-01-18 12:00']
      }.each do |name, (from, till)|
        conflict_for(member_of(season, first_name: name, last_name: 'X'), from, till)
      end

      fetch_conflicts

      expect(names).to contain_exactly('IntoStart X', 'PastEnd X', 'Spanning X')
    end

    it 'allows exactly 14 days and refuses 15' do
      fetch_conflicts(from: '2027-01-01', to: '2027-01-14')
      expect(response).to have_http_status(:ok)

      fetch_conflicts(from: '2027-01-01', to: '2027-01-15')
      expect(response).to have_http_status(:unprocessable_entity)
      expect(body['error']).to include('14 days')
    end

    {
      'missing' => [nil, '2027-01-17'],
      'not a date' => %w[saturday 2027-01-17],
      'in another format' => ['01/16/2027', '2027-01-17'],
      'impossible' => %w[2027-02-30 2027-03-01],
      'nested' => [{ 'x' => '1' }, '2027-01-17'],
      'backwards' => %w[2027-01-17 2027-01-16]
    }.each do |description, (from, to)|
      it "refuses a range that is #{description}" do
        fetch_conflicts(from: from, to: to)

        expect(response).to have_http_status(:unprocessable_entity)
        expect(body['error']).to be_present
      end
    end
  end

  describe 'seasons and membership' do
    it "uses the section from the conflict's own season" do
      last_season = create(:season, year: '2026')
      next_season = create(:season, year: '2028')
      user = create(:user)
      create(:seasons_user, user: user, season: last_season, ensemble: 'CC2', section: 'Tenors')
      create(:seasons_user, user: user, season: season, ensemble: 'World', section: 'Snare')
      create(:seasons_user, user: user, season: next_season, ensemble: 'CC2', section: 'Metals')
      conflict_for(user, '2027-01-16 10:00', '2027-01-16 12:00')

      fetch_conflicts

      expect(body['conflicts']).to contain_exactly(include('ensemble' => 'World', 'section' => 'Snare'))
    end

    it 'leaves out someone removed from that season, even if they are active in another' do
      user = member_of(season, role: SeasonsUser::REMOVED_ROLE)
      create(:seasons_user, user: user, season: create(:season, year: '2028'))
      conflict_for(user, '2027-01-16 10:00', '2027-01-16 12:00')

      fetch_conflicts

      expect(body['conflicts']).to be_empty
    end

    it 'leaves out a deleted user whose conflicts were left behind' do
      conflict_for(member, '2027-01-16 10:00', '2027-01-16 12:00')
      member.update_columns(deleted_at: Time.current)

      fetch_conflicts

      expect(body['conflicts']).to be_empty
    end
  end

  it 'returns the events overlapping the range' do
    create(:event, season: season, name: 'Camp',
                   start_date: Time.zone.parse('2027-01-15 18:00'), end_date: Time.zone.parse('2027-01-16 21:00'))
    create(:event, season: season, name: 'Later',
                   start_date: Time.zone.parse('2027-01-23 09:00'), end_date: Time.zone.parse('2027-01-23 21:00'))

    fetch_conflicts

    expect(body['events']).to eq(
      [{ 'name' => 'Camp', 'start' => '2027-01-15T18:00:00-05:00', 'end' => '2027-01-16T21:00:00-05:00' }]
    )
  end

  it 'runs the same number of queries however many people have conflicts' do
    count_queries = lambda do
      count = 0
      counter = ->(*, payload) { count += 1 unless %w[SCHEMA TRANSACTION].include?(payload[:name]) }
      ActiveSupport::Notifications.subscribed(counter, 'sql.active_record') { fetch_conflicts }
      count
    end
    conflict_for(member, '2027-01-16 10:00', '2027-01-16 12:00')
    count_queries.call
    with_one = count_queries.call
    3.times { conflict_for(member_of(season), '2027-01-16 10:00', '2027-01-16 12:00') }

    expect(count_queries.call).to eq(with_one)
    expect(body['conflicts'].size).to eq(4)
  end
end
