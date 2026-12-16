# frozen_string_literal: true

module ProductionCopy
  # Decides what happens to every production column on its way into a local copy.
  # A column with no rule stops the import, so a new one can't leak before
  # someone has decided whether it's personal.
  class Scrubber
    UnknownColumns = Class.new(StandardError)

    PASSWORD = 'abc12345'
    PLACEHOLDER = '[scrubbed]'

    # The app's owner, who asked to keep logging in with their own address.
    REAL_EMAIL_USER_ID = '1'

    # The triage page reads a conflict's history out of these descriptions, so
    # the ones that provably carry no names survive.
    SAFE_DESCRIPTIONS = [
      %r{\AConflict for [A-Z][a-z]{2}, \d{1,2}/\d{1,2} \d{2}:\d{2} [AP]M marked (pending|approved|denied|resolved)\z},
      /\APayment of \$\d+\.\d{2} made\z/
    ].freeze

    KEEP = {
      'activities' => %w[id user_id created_at updated_at activity_date created_by_id activity_type],
      'calendar_donations' => %w[id user_id amount donation_date created_at updated_at season_id
                                 calendar_fundraiser_id],
      'calendar_fundraisers' => %w[id user_id season_id created_at updated_at],
      'conflict_statuses' => %w[id name created_at updated_at],
      'conflicts' => %w[id user_id start_date end_date status_id created_at updated_at deleted_at season_id],
      'default_schedule_entries' => %w[id season_id ensemble section_group vet_status pay_date amount_cents
                                       created_at updated_at],
      'events' => %w[id season_id name start_date end_date],
      'inventory_categories' => %w[id name created_at updated_at],
      'inventory_email_rules' => %w[id mail_to_user_id inventory_item_id threshold operator created_at updated_at],
      'inventory_items' => %w[id name quantity inventory_category_id created_at updated_at deleted_at],
      'inventory_transactions' => %w[id created_at updated_at user_id performed_on inventory_item_id
                                     previous_quantity change],
      'payment_intents' => %w[id amount user_id season_id created_at updated_at],
      'payment_schedule_entries' => %w[id payment_schedule_id amount pay_date],
      'payment_schedules' => %w[id user_id season_id],
      'payment_types' => %w[id name created_at updated_at],
      'payments' => %w[id user_id payment_type_id amount date_paid created_at updated_at deleted_at season_id],
      'seasons' => %w[id year created_at updated_at conflict_submission_open calendar_fundraiser_enabled],
      'seasons_users' => %w[id season_id user_id section ensemble role],
      'users' => %w[id created_at updated_at deleted_at inventory_access whistleblower_recipient]
    }.freeze

    REPLACE = {
      'activities' => { 'description' => :description },
      'calendar_donations' => { 'notes' => :placeholder, 'donor_name' => :full_name },
      'conflicts' => { 'reason' => :placeholder },
      'payment_intents' => { 'stripe_pi_id' => :stripe_id },
      'payments' => { 'notes' => :placeholder },
      'users' => {
        'first_name' => :first_name,
        'last_name' => :last_name,
        'email' => :email,
        'username' => :username,
        'phone' => :phone,
        'encrypted_password' => :password,
        'public_token' => :public_token,
        'reset_password_token' => :clear,
        'reset_password_sent_at' => :clear,
        'remember_created_at' => :clear
      }
    }.freeze

    def initialize
      @emails = Set.new
    end

    def self.unknown_columns(table, columns)
      columns - KEEP.fetch(table, []) - REPLACE.fetch(table, {}).keys
    end

    def scrub(table, row)
      unknown = self.class.unknown_columns(table, row.keys)
      if unknown.any?
        raise UnknownColumns, "No scrubbing rule for #{table}: #{unknown.join(', ')}. " \
                              'Add each to KEEP or REPLACE in lib/production_copy/scrubber.rb'
      end

      replacements = REPLACE.fetch(table, {})
      row.to_h do |column, value|
        rule = replacements[column]
        # Blanks stay blank: a missing value is often the thing being debugged.
        [column, rule && value.present? ? send(rule, value, row['id']) : value]
      end
    end

    private

    def description(value, _id)
      SAFE_DESCRIPTIONS.any? { |safe| safe.match?(value) } ? value : PLACEHOLDER
    end

    def placeholder(_value, _id)
      PLACEHOLDER
    end

    def clear(_value, _id)
      nil
    end

    def email(value, id)
      return value if id == REAL_EMAIL_USER_ID

      name = [first_name(nil, id), last_name(nil, id)].map { |part| part.downcase.gsub(/[^a-z]/, '') }.join('.')
      # Fake names repeat, and the column is uniquely indexed.
      name = "#{name}.#{id}" unless @emails.add?(name)
      "#{name}@example.com"
    end

    def username(_value, id)
      "user#{id}"
    end

    def phone(_value, id)
      format('555-%07d', id.to_i)
    end

    def stripe_id(_value, id)
      "pi_scrubbed_#{id}"
    end

    def public_token(_value, _id)
      SecureRandom.base58(User::PUBLIC_TOKEN_LENGTH)
    end

    def password(_value, _id)
      @password ||= Devise::Encryptor.digest(User, PASSWORD)
    end

    def first_name(_value, id)
      fake(id) { Faker::Name.first_name }
    end

    def last_name(_value, id)
      fake(id) { Faker::Name.last_name }
    end

    def full_name(_value, id)
      "#{first_name(nil, id)} #{last_name(nil, id)}"
    end

    # Seeded by id so someone keeps the same fake name from one refresh to the next.
    def fake(id)
      original = Faker::Config.random
      Faker::Config.random = Random.new(id.to_i)
      yield
    ensure
      Faker::Config.random = original
    end
  end
end
