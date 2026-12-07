# frozen_string_literal: true

# Keeps UserCheck inside the free plan's 1,000 lookups a month and one a
# second (#1049). See lib/user_check_budget.rb.
#
# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', 'spec', 'spec_helper')
)

RSpec.describe UserCheck::Budget do
  let(:api) { 'https://api.usercheck.com/domain' }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }

  def clean(domain)
    stub_request(:get, "#{api}/#{domain}")
      .to_return(status: 200, body: { disposable: false, relay_domain: false, mx: true }.to_json)
  end

  # The test environment's cache is a null store, which would hide the counting.
  before { allow(Rails).to receive(:cache).and_return(cache) }

  around do |example|
    ENV['ALAVETELI_USERCHECK_API_KEY'] = 'test-key'
    example.run
  ensure
    ENV.delete('ALAVETELI_USERCHECK_API_KEY')
  end

  describe 'staying inside the free plan' do
    let(:now) { Time.current }

    around do |example|
      ENV['ALAVETELI_USERCHECK_MONTHLY_LIMIT'] = limit
      example.run
    ensure
      ENV.delete('ALAVETELI_USERCHECK_MONTHLY_LIMIT')
    end

    context 'with a limit of two lookups' do
      let(:limit) { '2' }

      it 'stops sending once the limit is used, and says so once a day' do
        allow(Rails.logger).to receive(:warn)

        %w[a.test b.test c.test d.test].each_with_index do |domain, i|
          clean(domain)
          travel_to(now + (i * 2).seconds) { UserCheck.lookup(domain) }
        end

        expect(WebMock).to have_requested(:get, %r{#{api}/[a-d]\.test}).twice
        expect(Rails.logger).to have_received(:warn).with(/2 lookups used in the last 31 days/).once
      end

      it 'counts lookups over a rolling 31 days, so the budget frees up as they age out' do
        %w[a.test b.test].each_with_index do |domain, i|
          clean(domain)
          travel_to(now + (i * 2).seconds) { UserCheck.lookup(domain) }
        end
        clean('c.test')

        travel_to(now + 10.seconds) { expect(UserCheck.lookup('c.test')).to be_nil }
        travel_to(now + 33.days) { expect(UserCheck.lookup('c.test')).to be_present }
      end
    end

    context 'with a limit just above the live traffic reserve' do
      let(:limit) { (UserCheck::Budget::LIVE_TRAFFIC_RESERVE + 1).to_s }

      it 'lets a backfill spend only what is left over, but lets sign-ups use the rest' do
        %w[a.test b.test c.test].each { |domain| clean(domain) }

        expect(UserCheck.lookup('a.test', backfill: true)).to be_present
        expect(UserCheck.lookup('b.test', backfill: true)).to be_nil
        expect(UserCheck.lookup('c.test')).to be_present
        expect(WebMock).not_to have_requested(:get, "#{api}/b.test")
      end

      it 'remembers a clean backfill verdict for as long as a flagged one' do
        clean('a.test')
        UserCheck.lookup('a.test', backfill: true)

        travel_to(Time.current + 20.days) { UserCheck.lookup('a.test') }

        expect(WebMock).to have_requested(:get, "#{api}/a.test").once
      end
    end
  end

  describe '.reset!' do
    it 'forgets counted lookups, so live checks resume after a plan change' do
      ENV['ALAVETELI_USERCHECK_MONTHLY_LIMIT'] = '1'
      clean('a.test')
      clean('b.test')
      now = Time.current
      travel_to(now) { UserCheck.lookup('a.test') }
      travel_to(now + 2.seconds) { expect(UserCheck.lookup('b.test')).to be_nil }

      described_class.reset!

      travel_to(now + 4.seconds) { expect(UserCheck.lookup('b.test')).to be_present }
    ensure
      ENV.delete('ALAVETELI_USERCHECK_MONTHLY_LIMIT')
    end
  end

  describe 'the rate limit' do
    it 'allows one lookup a second, and a lookup that loses the race is tried again later' do
      clean('a.test')
      clean('b.test')
      now = Time.current

      travel_to(now) do
        expect(UserCheck.lookup('a.test')).to be_present
        expect(UserCheck.lookup('b.test')).to be_nil
      end
      travel_to(now + 2.seconds) { expect(UserCheck.lookup('b.test')).to be_present }
    end
  end
end
