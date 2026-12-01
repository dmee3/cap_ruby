# frozen_string_literal: true

require 'rails_helper'

RSpec.describe DuesSlackReport do
  let(:season) { create(:season, year: '2027') }
  let(:monday) { Date.new(2026, 11, 30) }
  let(:payment_type) { create(:payment_type, name: 'Venmo') }

  def member(first_name)
    create(:user, first_name: first_name, last_name: 'Test').tap do |u|
      create(:seasons_user, user: u, season: season, role: 'member', ensemble: 'World', section: 'Snare')
      create(:payment_schedule, user: u, season: season).tap do |s|
        create(:payment_schedule_entry, payment_schedule: s, pay_date: monday - 30, amount: 50_000)
      end
    end
  end

  def text(on: monday)
    described_class.payload(season, on: on)[:blocks].filter_map { |b| b.dig(:text, :text) }.join("\n")
  end

  it 'posts only on Mondays and Thursdays' do
    days = (monday...(monday + 7)).select { |d| described_class.post_day?(d) }
    expect(days.map(&:wday)).to eq([1, 4])
  end

  it 'lists payments entered since the previous post day, by entry time rather than date paid' do
    payer = member('Keyed')
    create(:payment, user: payer, season: season, payment_type: payment_type, amount: 12_500,
                     date_paid: monday - 20, created_at: monday.prev_day.noon)
    create(:payment, user: payer, season: season, payment_type: payment_type, amount: 9_900,
                     date_paid: monday - 5, created_at: (monday - 5).noon)

    expect(text).to include('since Thu 11/26:* 1 for $125', 'Keyed Test · $125 Venmo (paid 11/10)')
    expect(text).not_to include('$99')
  end

  it 'lists who is behind, most owed first' do
    member('Owes')
    create(:payment, user: member('Partial'), season: season, payment_type: payment_type, amount: 40_000,
                     date_paid: monday - 30)

    expect(text).to match(%r{Behind on dues:\* 2\n• Owes Test \(World / Snare\) · \$500 past due\n• Partial Test})
  end
end
