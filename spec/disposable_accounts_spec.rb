# frozen_string_literal: true

# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', 'spec', 'spec_helper')
)

RSpec.describe DisposableAccounts do
  let(:out) { StringIO.new }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }

  # A null store (the test default) would make every lookup a fresh request.
  before { allow(Rails).to receive(:cache).and_return(cache) }

  around do |example|
    ENV['ALAVETELI_USERCHECK_API_KEY'] = 'test-key'
    example.run
  ensure
    ENV.delete('ALAVETELI_USERCHECK_API_KEY')
  end

  def respond_with(domain, **fields)
    stub_request(:get, "https://api.usercheck.com/domain/#{domain}")
      .to_return(status: 200, body: { relay_domain: false, mx: true }.merge(fields).to_json)
  end

  let!(:burner_user) { FactoryBot.create(:user, email: 'person.one@burner.test') }
  let!(:shouting_burner_user) { FactoryBot.create(:user, email: 'Person.Two@BURNER.test') }
  let!(:clean_user) { FactoryBot.create(:user, email: 'person.three@example.com') }

  before do
    respond_with('burner.test', disposable: true)
    respond_with('example.com', disposable: false)
    # Every other fixture domain is clean too.
    stub_request(:get, %r{api.usercheck.com/domain/})
      .to_return(status: 200, body: { disposable: false, relay_domain: false, mx: true }.to_json)
    # WebMock matches the most recently declared stub first, so re-declare the
    # specific ones last.
    respond_with('burner.test', disposable: true)
  end

  def run(**options)
    described_class.tag_accounts(pause: 0, out: out, **options)
  end

  it 'changes nothing on a dry run, but says what it would do' do
    run(dryrun: true)

    expect(burner_user.reload).not_to have_tag(described_class::TAG)
    expect(out.string).to include('DRY RUN: would tag 2 accounts')
  end

  it 'tags every capitalisation of a disposable domain, and nobody else' do
    run(dryrun: false)

    expect(burner_user.reload.has_tag?(described_class::TAG)).to be true
    expect(shouting_burner_user.reload.has_tag?(described_class::TAG)).to be true
    expect(clean_user.reload.has_tag?(described_class::TAG)).to be false
  end

  it 'prints ids, dates and the disposable domain, never an address or name' do
    run(dryrun: false)

    expect(out.string).to include("#{burner_user.id}\t")
    expect(out.string).not_to include('person.one')
    expect(out.string).not_to include(burner_user.name)
  end

  it 'leaves accounts already tagged alone' do
    burner_user.add_tag_if_not_already_present(described_class::TAG)
    burner_user.save!

    run(dryrun: false)

    expect(out.string).to include('Tagged 1 accounts')
  end

  it 'does nothing without an API key' do
    ENV.delete('ALAVETELI_USERCHECK_API_KEY')

    run(dryrun: false)

    expect(out.string).to include('USERCHECK_API_KEY is not set')
    expect(burner_user.reload.has_tag?(described_class::TAG)).to be false
  end

  it 'stops when lookups keep failing, rather than spend the quota' do
    stub_request(:get, %r{api.usercheck.com/domain/}).to_return(status: 429, body: '{}')
    FactoryBot.create_list(:user, 8).each_with_index do |user, i|
      user.update!(email: "bulk#{i}@bulk#{i}.test")
    end

    run(dryrun: false)

    expect(out.string).to include('Stopped at domain 5 of').and include('5 lookups in a row failed')
    expect(WebMock).to have_requested(:get, %r{api.usercheck.com/domain/}).times(5)
  end

  it 'works through the newest accounts first' do
    FactoryBot.create(:user, email: 'old.person@old.test', created_at: 5.years.ago)

    run(dryrun: true, limit: 1)

    expect(WebMock).to have_requested(:get, %r{api.usercheck.com/domain/}).once
    expect(WebMock).not_to have_requested(:get, 'https://api.usercheck.com/domain/old.test')
  end

  it 'stops when the budget for backfills is spent, and a re-run carries on from there' do
    reserve = UserCheck::Budget::LIVE_TRAFFIC_RESERVE
    ENV['ALAVETELI_USERCHECK_MONTHLY_LIMIT'] = (reserve + 1).to_s

    run(dryrun: true)

    expect(out.string).to include('the lookup budget for backfills is spent')
    expect(WebMock).to have_requested(:get, %r{api.usercheck.com/domain/}).once

    ENV['ALAVETELI_USERCHECK_MONTHLY_LIMIT'] = (reserve + 2).to_s
    run(dryrun: true)

    # The first domain is remembered, so the re-run spends its one lookup on the second.
    expect(WebMock).to have_requested(:get, %r{api.usercheck.com/domain/}).twice
  ensure
    ENV.delete('ALAVETELI_USERCHECK_MONTHLY_LIMIT')
  end

  it 'does not mistake a malformed domain for a failed lookup' do
    FactoryBot.create_list(:user, 6).each_with_index do |user, i|
      user.update_columns(email: "odd#{i}@bücher#{i}.example")
    end

    run(dryrun: true)

    expect(out.string).not_to include('Stopping')
  end

  it 'caps the number of domains looked up with LIMIT' do
    run(dryrun: true, limit: 1)

    expect(WebMock).to have_requested(:get, %r{api.usercheck.com/domain/}).once
  end
end
