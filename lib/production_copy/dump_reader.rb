# frozen_string_literal: true

module ProductionCopy
  # Reads the plain-SQL output of `pg_restore --data-only`, where each table is
  # a COPY statement followed by tab-separated rows and a `\.` line.
  class DumpReader
    Error = Class.new(StandardError)

    COPY = /\ACOPY (?:public\.)?"?(?<table>\w+)"? \((?<columns>.+)\) FROM stdin;\Z/.freeze
    ESCAPES = { 'b' => "\b", 'f' => "\f", 'n' => "\n", 'r' => "\r", 't' => "\t", 'v' => "\v" }.freeze

    def initialize(io)
      @io = io
    end

    def each_row
      while (line = @io.gets)
        next unless (copy = COPY.match(line.chomp))

        columns = copy[:columns].delete('"').split(', ')
        read_rows(copy[:table]) { |values| yield copy[:table], columns.zip(values).to_h }
      end
    end

    private

    def read_rows(table)
      while (line = @io.gets)
        line = line.chomp
        return if line == '\.'

        yield(line.split("\t", -1).map { |field| unescape(field) })
      end
      raise Error, "The dump ends partway through #{table}"
    end

    def unescape(field)
      return nil if field == '\N'

      field.gsub(/\\(.)/) { ESCAPES.fetch(Regexp.last_match(1), Regexp.last_match(1)) }
    end
  end
end
