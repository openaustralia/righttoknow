# frozen_string_literal: true

# Disposable and relay email domain checks (#1049). The UserCheck API is the
# one thing faked here, with WebMock at the HTTP boundary. Everything else is
# real: the host's UserSpamScorer, its UserController sign-up path and the
# users table.
#
# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', 'spec', 'spec_helper')
)

RSpec.describe UserCheck do
  let(:api) { 'https://api.usercheck.com/domain' }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }

  def respond_with(domain, body = {}, status: 200, **fields)
    stub_request(:get, "#{api}/#{domain}")
      .to_return(status: status, body: body.merge(fields).to_json)
  end

  def disposable(domain = 'burner.test')
    respond_with(domain, disposable: true, relay_domain: false, mx: true)
  end

  def clean(domain = 'example.com')
    respond_with(domain, disposable: false, relay_domain: false, mx: true)
  end

  # The test environment's cache is a null store, which would hide everything
  # these examples are about. Swapping in a real store is the one stub here.
  before { allow(Rails).to receive(:cache).and_return(cache) }

  around do |example|
    ENV['ALAVETELI_USERCHECK_API_KEY'] = 'test-key'
    example.run
  ensure
    ENV.delete('ALAVETELI_USERCHECK_API_KEY')
  end

  describe '.lookup' do
    it 'returns the verdict and sends the key as a bearer token' do
      respond_with('mailinator.com', disposable: true, relay_domain: false, mx: true)

      expect(described_class.lookup('mailinator.com'))
        .to eq(disposable: true, relay: false, mx_valid: true)
      expect(WebMock).to have_requested(:get, "#{api}/mailinator.com")
        .with(headers: { 'Authorization' => 'Bearer test-key' })
    end

    it 'sends nothing without an API key' do
      ENV.delete('ALAVETELI_USERCHECK_API_KEY')

      expect(described_class.lookup('mailinator.com')).to be_nil
      expect(WebMock).not_to have_requested(:any, /usercheck/)
    end

    it 'looks up a domain once' do
      disposable
      2.times { described_class.lookup('Burner.test ') }

      expect(WebMock).to have_requested(:get, "#{api}/burner.test").once
    end

    it 'does not look up something that is not a plain domain' do
      ['', nil, 'no-dot', 'a/b.com', 'bücher.example', "x.com\n/evil", 'a b.com'].each do |bad|
        expect(described_class.lookup(bad)).to be_nil
      end
      expect(WebMock).not_to have_requested(:any, /usercheck/)
    end

    it 'keeps a flagged verdict longer than a clean one' do
      disposable
      clean
      now = Time.current
      travel_to(now) { described_class.lookup('burner.test') }
      travel_to(now + 2.seconds) { described_class.lookup('example.com') }

      travel_to(now + 3.days) { described_class.lookup('burner.test') }
      travel_to(now + 3.days + 2.seconds) { described_class.lookup('example.com') }

      expect(WebMock).to have_requested(:get, "#{api}/burner.test").once
      expect(WebMock).to have_requested(:get, "#{api}/example.com").twice
    end

    it 'gives no verdict, and backs off briefly, when the API fails' do
      respond_with('burner.test', { error: 'Too many requests' }, status: 429)

      expect(described_class.lookup('burner.test')).to be_nil
      expect(described_class.lookup('burner.test')).to be_nil
      expect(WebMock).to have_requested(:get, "#{api}/burner.test").once

      travel_to(6.minutes.from_now) { described_class.lookup('burner.test') }
      expect(WebMock).to have_requested(:get, "#{api}/burner.test").twice
    end

    it 'gives no verdict on a timeout' do
      stub_request(:get, "#{api}/burner.test").to_timeout

      expect(described_class.lookup('burner.test')).to be_nil
    end

    it 'never logs the domain' do
      respond_with('secret-agency.example', { error: 'nope' }, status: 500)
      allow(Rails.logger).to receive(:warn)

      described_class.lookup('secret-agency.example')

      expect(Rails.logger).to have_received(:warn).with(/HTTP 500/)
      expect(Rails.logger).not_to have_received(:warn).with(/secret-agency/)
    end
  end
end

# Controller specs need the controller as the described class, hence a second
# group rather than a nested one.
RSpec.describe UserController, type: :controller do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }

  # See the note at the top of this file: a null store would hide the caching,
  # and the lookups here would otherwise each hit the (faked) API.
  before { allow(Rails).to receive(:cache).and_return(cache) }

  around do |example|
    ENV['ALAVETELI_USERCHECK_API_KEY'] = 'test-key'
    ENV['ALAVETELI_ENABLE_ANTI_SPAM'] = 'true'
    UserCheck.register_scoring_methods
    example.run
  ensure
    UserCheck::SCORING_METHODS.each_key { UserSpamScorer.custom_scoring_methods.delete(_1) }
    ENV.delete('ALAVETELI_USERCHECK_API_KEY')
    ENV.delete('ALAVETELI_ENABLE_ANTI_SPAM')
  end

  def sign_up_at(domain)
    post :signup, params: { user_signup: { email: "newperson@#{domain}",
                                           name: 'New Person' } }
  end

  it 'blocks sign-up from a disposable domain' do
    stub_request(:get, 'https://api.usercheck.com/domain/burner.test')
      .to_return(status: 200, body: { disposable: true, relay_domain: false, mx: true }.to_json)

    expect { sign_up_at('burner.test') }.not_to change(User, :count)
    expect(User.find_by(email: 'newperson@burner.test')).to be_nil
  end

  it 'lets a clean domain sign up' do
    stub_request(:get, 'https://api.usercheck.com/domain/example.com')
      .to_return(status: 200, body: { disposable: false, relay_domain: false, mx: true }.to_json)

    expect { sign_up_at('example.com') }.to change(User, :count).by(1)
  end
end
