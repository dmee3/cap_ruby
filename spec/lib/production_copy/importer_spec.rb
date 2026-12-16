# frozen_string_literal: true

require 'rails_helper'

RSpec.describe ProductionCopy::Importer do
  let(:database) do
    SQLite3::Database.new(':memory:', results_as_hash: true).tap do |db|
      ActiveRecord::Base.connection.select_values(
        "SELECT sql FROM sqlite_master WHERE type = 'table' AND name IN ('users', 'conflicts', 'events')"
      ).each { |sql| db.execute(sql) }
    end
  end

  let(:users) do
    <<~'SQL'
      COPY public.users (id, first_name, last_name, email, username, encrypted_password, inventory_access, created_at, updated_at) FROM stdin;
      3	Realfirst	Reallast	real@home.test	realname	realhash	t	2026-01-02 03:04:05	2026-01-02 03:04:05.123456
      4	Otherfirst	Otherlast	other@home.test	othername	otherhash	f	2026-01-02 03:04:05	2026-01-02 03:04:05
      \.
    SQL
  end

  def import(sql)
    described_class.new(database).tap { |importer| importer.import(StringIO.new(sql)) }
  end

  it 'loads scrubbed people who can log in with the shared password' do
    import(users)

    user = database.get_first_row('SELECT * FROM users WHERE id = 3')
    expect(user.values.join(' ')).not_to match(/real/i)
    expect(Devise::Encryptor.compare(User, user['encrypted_password'], ProductionCopy::Scrubber::PASSWORD)).to be true
  end

  it 'stores Postgres booleans the way Rails reads them from SQLite' do
    import(users)

    expect(database.execute('SELECT inventory_access FROM users ORDER BY id').map(&:values)).to eq([[1], [0]])
  end

  it 'decodes escaped text and nulls' do
    import(<<~'SQL' + users)
      COPY public.events (id, season_id, name, start_date, end_date) FROM stdin;
      1	\N	Tab\there, line\nthere, slash \\n		2026-01-02 03:04:05
      \.

    SQL

    event = database.get_first_row('SELECT * FROM events')
    expect(event).to include('season_id' => nil, 'name' => "Tab\there, line\nthere, slash \\n", 'start_date' => '')
  end

  it 'loads nothing from a dump that is cut short' do
    expect { import(users.delete_suffix("\\.\n")) }.to raise_error(ProductionCopy::DumpReader::Error, /users/)

    expect(database.get_first_value('SELECT COUNT(*) FROM users')).to eq(0)
  end

  it 'refuses a dump with nobody in it' do
    expect { import('') }.to raise_error(described_class::Error, /No users/)
  end
end
