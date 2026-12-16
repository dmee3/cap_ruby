# frozen_string_literal: true

require 'rails_helper'

RSpec.describe ProductionCopy::Scrubber do
  subject(:scrubber) { described_class.new }

  it 'has a rule for every column in the schema' do
    connection = ActiveRecord::Base.connection
    tables = connection.tables - ProductionCopy::Importer::SKIPPED_TABLES
    missing = tables.flat_map do |table|
      described_class.unknown_columns(table, connection.columns(table).map(&:name)).map { |name| "#{table}.#{name}" }
    end

    expect(missing).to be_empty
  end

  it 'refuses a column nobody has made a decision about' do
    expect { scrubber.scrub('users', 'id' => '1', 'home_address' => '1 Main St') }
      .to raise_error(described_class::UnknownColumns, /users: home_address/)
  end

  it 'gives a person the same fake name on every refresh' do
    row = { 'id' => '7', 'first_name' => 'Realfirst', 'last_name' => 'Reallast' }

    expect(scrubber.scrub('users', row)).to eq(described_class.new.scrub('users', row))
  end

  describe 'emails' do
    def scrubbed(id)
      scrubber.scrub('users', 'id' => id, 'first_name' => 'Real', 'last_name' => 'Person', 'email' => 'real@home.test')
    end

    it 'are built from the fake name' do
      allow(Faker::Name).to receive_messages(first_name: 'Mary Ann', last_name: "O'Connell")

      expect(scrubbed('7')['email']).to eq('maryann.oconnell@example.com')
    end

    it 'stay unique when two people get the same fake name' do
      allow(Faker::Name).to receive_messages(first_name: 'Sam', last_name: 'Hill')

      expect([scrubbed('7'), scrubbed('8')].pluck('email')).to eq(%w[sam.hill@example.com sam.hill.8@example.com])
    end

    it 'keep the real address for user 1 only, whose name is still scrubbed' do
      owner = scrubbed('1')

      expect(owner['email']).to eq('real@home.test')
      expect(owner['first_name']).not_to eq('Real')
    end
  end

  it 'leaves blanks blank' do
    row = { 'id' => '7', 'phone' => nil, 'username' => '' }

    expect(scrubber.scrub('users', row)).to eq(row)
  end

  describe 'activity descriptions' do
    def scrubbed(description)
      scrubber.scrub('activities', 'id' => '1', 'description' => description)['description']
    end

    it 'keeps the ones ActivityLogger writes about conflicts and payments' do
      user = create(:user)
      %w[Pending Approved Denied Resolved].each do |name|
        status = ConflictStatus.find_or_create_by!(name: name)
        ActivityLogger.log_conflict(build(:conflict, user: user, conflict_status: status), user)
      end
      ActivityLogger.log_payment(build(:payment, user: user), user)

      descriptions = Activity.pluck(:description)
      expect(descriptions.size).to eq(5)
      expect(descriptions.map { |description| scrubbed(description) }).to eq(descriptions)
    end

    it 'replaces any that could name someone' do
      expect(scrubbed('Jane Doe removed from the 2026 season')).to eq('[scrubbed]')
      expect(scrubbed("Payment of $1.00 made\nby Jane Doe")).to eq('[scrubbed]')
    end
  end
end
