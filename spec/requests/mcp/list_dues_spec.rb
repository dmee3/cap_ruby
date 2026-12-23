# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'MCP list_dues', type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:season) { create(:season, year: '2027') }
  let(:payment_type) { create(:payment_type, name: 'Venmo') }
  let(:admin) { create(:user).tap { |user| create(:seasons_user, user: user, season: season, role: 'admin') } }
  let(:token) { connect(admin) }
  # $300 in October and December, so $600 due by today, then $300 and $200 still to come.
  let(:schedule) do
    [[Date.new(2026, 10, 1), 30_000], [Date.new(2026, 12, 1), 30_000],
     [Date.new(2027, 2, 1), 30_000], [Date.new(2027, 3, 1), 20_000]]
  end

  around { |example| travel_to(Time.zone.parse('2027-01-20 21:00')) { example.run } }

  def connect(user, scope: 'conflicts:read dues:read')
    sign_in user
    client_id = register_claude
    post '/oauth/authorize', params: authorize_params(client_id, scope: scope)
    tokens = exchange_code(client_id, code_from_redirect)
    sign_out user
    tokens['access_token']
  end

  def add(name, paid: 0, entries: schedule, season: self.season, **attrs)
    user = create(:user, first_name: name, last_name: 'X', phone: '614-555-0100')
    create(:seasons_user, user: user, season: season, ensemble: 'World', section: 'Snare', **attrs)
    if entries
      payment_schedule = create(:payment_schedule, user: user, season: season)
      entries.each do |date, cents|
        create(:payment_schedule_entry, payment_schedule: payment_schedule, pay_date: date, amount: cents)
      end
    end
    if paid.positive?
      create(:payment, user: user, season: season, amount: paid, payment_type: payment_type,
                       date_paid: Date.new(2027, 1, 5), notes: 'Private note')
    end
    user
  end

  def list_dues(token: self.token, **arguments)
    mcp_request('tools/call', { name: 'list_dues', arguments: { season: '2027' }.merge(arguments) }, token: token)
      .fetch('result')
  end

  def dues(**arguments)
    JSON.parse(list_dues(**arguments)['content'].first['text'])
  end

  def names(**arguments)
    dues(**arguments)['members'].pluck('name')
  end

  it "returns each member's standing as of today and nothing about single payments" do
    user = add('Cece', paid: 45_000, ensemble: 'CC2', section: 'Metals')
    create(:payment_intent, user: user, season_id: season.id, stripe_pi_id: 'pi_private_one')

    expect(dues).to eq(
      'season' => '2027',
      'as_of' => '2027-01-20',
      'members' => [{
        'name' => 'Cece X', 'ensemble' => 'CC2', 'section' => 'Metals',
        'due_to_date_cents' => 60_000, 'paid_cents' => 45_000, 'balance_cents' => -15_000,
        'total_dues_cents' => 110_000, 'next_payment' => { 'date' => '2027-02-01', 'amount_cents' => 30_000 }
      }],
      'totals' => {
        'member_count' => 1, 'behind_count' => 1, 'due_to_date_cents' => 60_000, 'paid_cents' => 45_000,
        'behind_cents' => 15_000
      }
    )
    [user.email, user.phone, 'Private note', 'Venmo', 'pi_private_one', '2027-01-05'].each do |secret|
      expect(response.body).not_to include(secret)
    end
  end

  it 'counts days in Eastern time, so late evening is still today' do
    add('Wes', entries: [[Date.new(2027, 1, 20), 10_000], [Date.new(2027, 1, 21), 10_000]])

    expect(dues['members'].sole).to include('due_to_date_cents' => 10_000, 'balance_cents' => -10_000)
  end

  it 'gives as the next payment only what earlier money does not already cover' do
    add('Ahead', paid: 75_000)
    add('Done', paid: 110_000)

    ahead = include('name' => 'Ahead X', 'balance_cents' => 15_000,
                    'next_payment' => { 'date' => '2027-02-01', 'amount_cents' => 15_000 })
    done = include('name' => 'Done X', 'balance_cents' => 50_000, 'next_payment' => nil)

    expect(dues['members']).to match([ahead, done])
  end

  it 'leaves the season total empty for someone with no schedule, rather than calling them current' do
    add('Wes', entries: nil)

    expect(dues['members'].sole).to include(
      'due_to_date_cents' => 0, 'paid_cents' => 0, 'balance_cents' => 0,
      'total_dues_cents' => nil, 'next_payment' => nil
    )
  end

  it 'agrees with the admin dashboard on what is due, paid and behind' do
    add('Behind', paid: 45_000)
    add('Ahead', paid: 75_000, ensemble: 'CC2')
    add('Nothing', entries: nil)
    rows = DuesBreakdown.call(season.id)

    expect(dues['totals']).to eq(
      'member_count' => rows.sum { |row| row[:member_count] },
      'behind_count' => rows.sum { |row| row[:behind_count] },
      'due_to_date_cents' => rows.sum { |row| row[:due_cents] },
      'paid_cents' => rows.sum { |row| row[:collected_cents] },
      'behind_cents' => rows.sum { |row| row[:behind_cents] }
    )
  end

  it 'can be narrowed to one ensemble and to those behind' do
    add('Wes', paid: 60_000)
    add('Will', paid: 10_000)
    add('Cece', paid: 10_000, ensemble: 'CC2')

    expect(names).to eq(['Cece X', 'Wes X', 'Will X'])
    expect(names(ensemble: 'CC2')).to eq(['Cece X'])
    expect(names(behind_only: true)).to eq(['Cece X', 'Will X'])
    expect(dues(ensemble: 'World', behind_only: true)).to include(
      'members' => [include('name' => 'Will X')],
      'totals' => include('member_count' => 1, 'behind_cents' => 50_000)
    )
  end

  it 'leaves out staff, people removed from the season and deleted accounts' do
    %w[staff coordinator admin removed].each { |role| add(role, role: role) }
    add('Deleted').update_columns(deleted_at: Time.current)

    expect(dues['members']).to be_empty
  end

  describe 'who can see dues' do
    it 'refuses a season the admin does not run, the same way as one that does not exist' do
      other = create(:season, year: '2028')
      create(:seasons_user, user: admin, season: other, role: 'coordinator')
      add('Theirs', season: other, paid: 10_000)

      results = %w[2028 1999].map { |year| list_dues(season: year) }

      expect(results.uniq).to contain_exactly(
        include('isError' => true, 'content' => [include('text' => 'No such season. Available: 2027')])
      )
    end

    it 'refuses someone who is now only a coordinator, though they approved dues as an admin' do
      token
      admin.seasons_users.sole.update!(role: 'coordinator')
      add('Wes', paid: 10_000)

      expect(list_dues).to include('isError' => true, 'content' => [include('text' => 'No such season. Available: ')])
    end

    it 'refuses a sign-in that was not approved for dues, as every earlier one was not' do
      add('Wes', paid: 10_000)

      result = list_dues(token: connect(admin, scope: 'conflicts:read'))

      expect(result).to include('isError' => true, 'content' => [include('text' => McpTools::ListDues::NOT_APPROVED)])
      expect(response.body).not_to include('Wes X')
    end
  end

  describe 'the consent screen' do
    let(:coordinator) do
      create(:user).tap { |user| create(:seasons_user, user: user, season: season, role: 'coordinator') }
    end
    let(:client_id) { register_claude }

    def ask(user)
      sign_in user
      get '/oauth/authorize', params: authorize_params(client_id, scope: 'conflicts:read dues:read')
      Nokogiri::HTML(response.body).css('input[name=scope]').map { |input| input['value'] }.uniq
    end

    it 'asks admins about dues' do
      expect(ask(admin)).to eq(['conflicts:read dues:read'])
      expect(response.body).to include('stands on dues').and include('contact details or single payments')
    end

    it 'does not ask coordinators about dues, and leaves it out of what they approve' do
      expect(ask(coordinator)).to eq(['conflicts:read'])
      expect(response.body).not_to include('stands on dues')
      expect(response.body).to include('contact details or dues')
    end

    it 'refuses dues to a coordinator who asks for it anyway' do
      sign_in coordinator

      post '/oauth/authorize', params: authorize_params(client_id, scope: 'conflicts:read dues:read')

      expect(response).to have_http_status(:forbidden)
      expect(Doorkeeper::AccessGrant.count).to eq(0)
    end
  end
end
