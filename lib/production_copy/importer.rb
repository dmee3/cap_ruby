# frozen_string_literal: true

module ProductionCopy
  # Loads a production dump into a SQLite database that already has the schema.
  # Rows are scrubbed in memory, so the originals are never written to it.
  class Importer
    Error = Class.new(StandardError)

    RAILS_TABLES = %w[ar_internal_metadata schema_migrations].freeze
    # Live credentials, and useless outside production anyway.
    OAUTH_TABLES = %w[oauth_applications oauth_access_grants oauth_access_tokens].freeze
    SKIPPED_TABLES = (RAILS_TABLES + OAUTH_TABLES).freeze
    BOOLEANS = { 't' => 1, 'f' => 0 }.freeze

    attr_reader :counts, :migrations

    def initialize(database)
      @database = database
      @scrubber = Scrubber.new
      @counts = Hash.new(0)
      @migrations = []
      @booleans = {}
    end

    def import(io)
      @database.transaction do
        DumpReader.new(io).each_row do |table, row|
          @migrations << row['version'] if table == 'schema_migrations'
          next if SKIPPED_TABLES.include?(table)

          insert(table, @scrubber.scrub(table, row))
          @counts[table] += 1
        end
        raise Error, 'No users came out of the dump; any pg_restore error is above.' if @counts['users'].zero?
      end
    end

    private

    def insert(table, row)
      columns = row.keys.map { |column| %("#{column}") }.join(', ')
      values = row.map { |column, value| booleans(table).include?(column) ? BOOLEANS[value] : value }
      @database.execute(
        %(INSERT INTO "#{table}" (#{columns}) VALUES (#{(['?'] * values.size).join(', ')})), values
      )
    end

    def booleans(table)
      @booleans[table] ||= @database.table_info(table)
                                    .select { |column| column['type'].casecmp?('boolean') }
                                    .map { |column| column['name'] }
    end
  end
end
