# frozen_string_literal: true

require 'rails_helper'

RSpec.describe DuesSlackReport do
  let(:season) { create(:season, year: '2027') }
  let(:payment_type) { create(:payment_type) }

  def member(first_name, ensemble: 'World', last_name: 'Test')
    create(:user, first_name: first_name, last_name: last_name).tap do |u|
      create(:seasons_user, user: u, season: season, role: 'member', ensemble: ensemble, section: 'Snare')
      create(:payment_schedule, user: u, season: season).tap do |s|
        create(:payment_schedule_entry, payment_schedule: s, pay_date: Date.current - 30, amount: 50_000)
      end
    end
  end

  def texts
    described_class.payload(season)[:blocks].flat_map { |b| [b.dig(:text, :text), *b[:fields]&.pluck(:text)] }.compact
  end

  it 'posts only on Tuesday evenings and Thursday mornings' do
    week = Date.new(2026, 11, 30)...Date.new(2026, 12, 7)
    runs = week.flat_map { |d| [d.in_time_zone.change(hour: 9), d.in_time_zone.change(hour: 17)] }
    posts = runs.select { |t| described_class.post_time?(t) }
    expect(posts.map { |t| [t.wday, t.hour] }).to eq([[2, 17], [4, 9]])
  end

  it 'calls World CCW and leaves other ensembles as they are' do
    member('Wendy')
    member('Cass', ensemble: 'CC2')

    expect(texts.join("\n")).to include('*CCW* · 1 member', '*CC2* · 1 member', ':red_circle: *CCW behind (1)*',
                                        ':red_circle: *CC2 behind (1)*')
    expect(texts.join("\n")).not_to include('World')
  end

  it "lists each ensemble's behind members under it, most owed first" do
    member('Owes')
    create(:payment, user: member('Partial'), season: season, payment_type: payment_type, amount: 40_000,
                     date_paid: Date.current - 30)
    member('Other', ensemble: 'CC2')

    expect(texts).to include(":red_circle: *CCW behind (2)*\n• $500 · Owes Test (Snare)\n• $100 · Partial Test (Snare)",
                             ":red_circle: *CC2 behind (1)*\n• $500 · Other Test (Snare)")
  end

  it 'cuts a behind list short before Slack would reject the section' do
    60.times { |i| member("Member#{i}", last_name: 'Withaverylonglastnamethatgoesonandonforever') }

    list = texts.find { |t| t.start_with?(':red_circle: *CCW behind (60)*') }
    expect(list.length).to be <= 3_000
    expect(list).to match(/…and \d+ more\z/)
  end
end
