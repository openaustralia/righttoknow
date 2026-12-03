# frozen_string_literal: true

# How the UserCheck verdicts become spam scores (#1049), through the host's real
# UserSpamScorer. The UserCheck API is the one thing faked, with WebMock.
#
# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', 'spec', 'spec_helper')
)

RSpec.describe UserCheck, 'scoring' do
  let(:api) { 'https://api.usercheck.com/domain' }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }

  def respond_with(domain, body = {}, status: 200, **fields)
    stub_request(:get, "#{api}/#{domain}")
      .to_return(status: status, body: body.merge(fields).to_json)
  end

  def clean(domain = 'example.com')
    respond_with(domain, disposable: false, relay_domain: false, mx: true)
  end

  # The test environment's cache is a null store, which would hide the caching.
  before { allow(Rails).to receive(:cache).and_return(cache) }

  around do |example|
    ENV['ALAVETELI_USERCHECK_API_KEY'] = 'test-key'
    example.run
  ensure
    ENV.delete('ALAVETELI_USERCHECK_API_KEY')
  end

  describe '.score' do
    it 'defaults to the WhatDoTheyKnow weights' do
      expect(%i[disposable relay invalid_mx].map { UserCheck.score(_1) })
        .to eq([20, 10, 5])
    end

    it 'can be set per site' do
      ENV['ALAVETELI_USERCHECK_RELAY_SCORE'] = '3'
      expect(UserCheck.score(:relay)).to eq(3)
    ensure
      ENV.delete('ALAVETELI_USERCHECK_RELAY_SCORE')
    end

    it 'accepts 0, which runs the check without it ever blocking anyone' do
      ENV['ALAVETELI_USERCHECK_DISPOSABLE_SCORE'] = '0'
      expect(UserCheck.score(:disposable)).to eq(0)
    ensure
      ENV.delete('ALAVETELI_USERCHECK_DISPOSABLE_SCORE')
    end

    it 'ignores a value that is not a number' do
      ENV['ALAVETELI_USERCHECK_RELAY_SCORE'] = 'lots'
      expect(UserCheck.score(:relay)).to eq(10)
    ensure
      ENV.delete('ALAVETELI_USERCHECK_RELAY_SCORE')
    end
  end

  describe 'spam scoring' do
    # What the host's sign-up, sign-in and email-change checks use
    # (app/controllers/concerns/user_spam_check.rb), trimmed to the part that
    # matters here: the threshold. Registered methods are merged in by
    # UserSpamScorer#initialize.
    let(:scorer) { UserSpamScorer.new(spam_score_threshold: 12, score_mappings: {}) }

    around do |example|
      UserCheck.register_scoring_methods
      example.run
    ensure
      UserCheck::SCORING_METHODS.each_key do |name|
        UserSpamScorer.custom_scoring_methods.delete(name)
      end
    end

    def user_at(domain)
      FactoryBot.build(:user, email: "someone@#{domain}")
    end

    it 'treats a disposable domain as spam on its own' do
      respond_with('burner.test', disposable: true, relay_domain: false, mx: true)

      expect(scorer.spam?(user_at('burner.test'))).to be true
    end

    it 'does not treat a clean domain as spam' do
      clean

      expect(scorer.spam?(user_at('example.com'))).to be false
    end

    it 'does not treat a relay domain, or an invalid MX, as spam on its own' do
      respond_with('relay.test', disposable: false, relay_domain: true, mx: true)
      respond_with('nomx.test', disposable: false, relay_domain: false, mx: false)

      expect(scorer.spam?(user_at('relay.test'))).to be false
      expect(scorer.spam?(user_at('nomx.test'))).to be false
    end

    it 'treats a relay domain with an invalid MX as spam' do
      respond_with('both.test', disposable: false, relay_domain: true, mx: false)

      expect(scorer.spam?(user_at('both.test'))).to be true
    end

    it 'does not count an MX lookup that failed as invalid' do
      respond_with('unknown.test', disposable: false, relay_domain: false, mx: nil)

      expect(scorer.score(user_at('unknown.test'))).to eq(0)
    end

    it 'scores nothing when the API is down' do
      stub_request(:get, "#{api}/burner.test").to_timeout

      expect(scorer.spam?(user_at('burner.test'))).to be false
    end
  end
end
