# frozen_string_literal: true

# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(File.join(File.dirname(__FILE__), '..', '..', '..', '..', 'spec', 'spec_helper'))

# JSON for a single message, backported from mysociety/alaveteli#9873.
# See lib/message_json_patches.rb.
RSpec.describe 'JSON for a single message', type: :request do
  let(:info_request) { event.info_request }
  let(:json) { JSON.parse(response.body) }

  # The default stub is needed because other settings are read through `get` too
  def stub_message_json_setting(enabled)
    allow(AlaveteliConfiguration).to receive(:get).and_call_original
    allow(AlaveteliConfiguration).to receive(:get)
      .with('ENABLE_MESSAGE_JSON', false).and_return(enabled)
  end

  before { stub_message_json_setting(true) }

  def host_url(path)
    "http://#{AlaveteliConfiguration.domain}#{path}"
  end

  it 'is still needed, as the host does not have its own' do
    host_controller = Rails.root.join('app/controllers/request_messages_controller.rb')

    expect(host_controller).not_to exist,
                                   'This Alaveteli includes mysociety/alaveteli#9873: ' \
                                   'delete the backport (see lib/message_json_patches.rb).'
  end

  shared_examples 'a public message' do
    it 'returns the message to a signed out visitor' do
      get path
      expect(response).to have_http_status(:ok)
      expect(json).to include('id' => message.id, 'from_name' => message.safe_from_name)
      expect(json['body']).to be_present
    end

    it 'links back to the message on the request page' do
      get path
      expect(json['url']).to eq(host_url("/request/#{info_request.url_title}##{anchor}"))
    end

    it 'is not found or linked to when the setting is off' do
      stub_message_json_setting(false)
      get path
      expect(response).to have_http_status(:not_found)

      get "/request/#{info_request.url_title}.json"
      expect(response.body).not_to include('message_url')
    end

    it 'can be cached, and is not for search engines' do
      get path
      expect(response.headers).to include('Cache-Control' => 'max-age=3600, public',
                                          'X-Robots-Tag' => 'noindex, nofollow')
      expect(response.headers['Set-Cookie']).to be_nil
    end

    it 'is linked from the JSON of the request' do
      get "/request/#{info_request.url_title}.json"
      json_event = json['info_request_events'].find { |e| e['id'] == event.id }
      expect(json_event['message_url']).to eq(host_url(path))
    end

    it 'is cleared from Varnish with the request page' do
      patterns = info_request.cached_urls.select { |url| url.start_with?('^') }
      expect(patterns.map { |pattern| Regexp.new(pattern) }).to include(match(path))
    end

    it 'applies censor rules' do
      info_request.censor_rules.create!(
        text: body_word, replacement: '[REDACTED]',
        last_edit_editor: 'test', last_edit_comment: 'test'
      )
      # As the admin pages do after adding a rule, to clear the cached body
      info_request.expire
      get path
      expect(json['body']).to include('[REDACTED]')
      expect(json['body']).not_to include(body_word)
    end

    %w[hidden requester_only].each do |prominence|
      it "is forbidden when the message is #{prominence}" do
        message.update!(prominence: prominence)
        get path
        expect(response).to have_http_status(:forbidden)
        expect(response.body).to be_empty
      end
    end

    it 'is forbidden while a report on the request is pending review' do
      info_request.report!('Contains personal information', '', FactoryBot.create(:user))
      get path
      expect(response).to have_http_status(:forbidden)
      expect(response.body).to be_empty
    end

    it 'is not found when the request is embargoed' do
      FactoryBot.create(:embargo, info_request: info_request)
      get path
      expect(response).to have_http_status(:not_found)
    end

    it 'is not found through another request' do
      get path.sub(info_request.url_title, FactoryBot.create(:info_request).url_title)
      expect(response).to have_http_status(:not_found)
    end
  end

  context 'with an incoming message' do
    let(:event) { FactoryBot.create(:response_event) }
    let(:message) { event.incoming_message }
    let(:anchor) { "incoming-#{message.id}" }
    let(:path) { "/request/#{info_request.url_title}/incoming/#{message.id}.json" }
    let(:body_word) { message.get_body_for_indexing.split.first }

    it_behaves_like 'a public message'
  end

  context 'with an outgoing message' do
    let(:event) { FactoryBot.create(:sent_event) }
    let(:message) { event.outgoing_message }
    let(:anchor) { "outgoing-#{message.id}" }
    let(:path) { "/request/#{info_request.url_title}/outgoing/#{message.id}.json" }
    let(:body_word) { message.get_body_for_text_display.split.last }

    it_behaves_like 'a public message'
  end

  it 'is explained on the API help page only when the setting is on' do
    get '/help/api'
    expect(response.body).to include('message_url')

    stub_message_json_setting(false)
    get '/help/api'
    expect(response.body).not_to include('message_url')
  end

  it 'links from an event without loading its message' do
    event = InfoRequestEvent.find(FactoryBot.create(:response_event).id)
    event.json_for_api(false)
    expect(event.association(:incoming_message)).not_to be_loaded
  end

  context 'with attachments' do
    let(:message) { FactoryBot.create(:incoming_message, :with_pdf_attachment) }
    let(:attachment) { message.get_attachments_for_display.first }
    let(:path) { "/request/#{message.info_request.url_title}/incoming/#{message.id}.json" }

    it 'links to each public attachment' do
      get path
      expect(json['attachments'].map { |a| a['url'] }).to eq(
        [host_url("/request/#{message.info_request.url_title}/response/#{message.id}/attach/" \
                  "#{attachment.url_part_number}/#{attachment.display_filename}")]
      )
    end

    it 'leaves out a hidden attachment' do
      attachment.update!(prominence: 'hidden', prominence_reason: 'private')
      get path
      expect(json['attachments']).to be_empty
    end

    it 'is cleared from Varnish when an attachment changes' do
      expect(attachment.cached_urls).to include(message.info_request.cached_messages_pattern)
    end
  end
end

RSpec.describe 'JSON for a message with quoted sections', type: :request do
  it 'includes the quoted text' do
    allow(AlaveteliConfiguration).to receive(:get).and_call_original
    allow(AlaveteliConfiguration).to receive(:get).with('ENABLE_MESSAGE_JSON', false).and_return(true)
    message = FactoryBot.create(:plain_incoming_message)
    message.update_columns(cached_main_body_text_folded: 'FOLDED_QUOTED_SECTION',
                           cached_main_body_text_unfolded: "Original Message\n\nThe answer is 42\n")

    get "/request/#{message.info_request.url_title}/incoming/#{message.id}.json"
    expect(JSON.parse(response.body)['body']).to eq("Original Message\n\nThe answer is 42")
  end
end

RSpec.describe 'Clearing cached message JSON after a censor rule changes' do
  include ActiveJob::TestHelper

  let!(:info_request) { FactoryBot.create(:info_request) }

  before do
    allow(AlaveteliConfiguration).to receive(:get).and_call_original
    allow(AlaveteliConfiguration).to receive(:get).with('ENABLE_MESSAGE_JSON', false).and_return(true)
    # NotifyCacheJob only queues itself when there is a Varnish to clear
    allow(AlaveteliConfiguration).to receive(:varnish_hosts).and_return(['varnish'])
    # Creating the request queues its own purge
    clear_enqueued_jobs
  end

  {
    'a user' => ->(request) { { user: request.user } },
    'an authority' => ->(request) { { public_body: request.public_body } },
    'every request' => ->(_request) { {} }
  }.each do |scope, attributes|
    it "clears each request's pages for a rule on #{scope}" do
      rule = FactoryBot.build(:global_censor_rule, attributes.call(info_request))
      perform_enqueued_jobs(only: InfoRequestExpireJob) { rule.expire_requests }

      expect(NotifyCacheJob).to have_been_enqueued.with(info_request)
    end
  end

  it 'clears them after the stored text is cleared, not before' do
    expect(info_request).to receive(:expire).ordered
    expect(NotifyCacheJob).to receive(:perform_later).with(info_request).ordered

    InfoRequestExpireJob.new.perform(info_request)
  end

  it 'does nothing extra when the setting is off' do
    allow(AlaveteliConfiguration).to receive(:get).with('ENABLE_MESSAGE_JSON', false).and_return(false)
    InfoRequestExpireJob.perform_now(info_request)

    expect(NotifyCacheJob).not_to have_been_enqueued
  end
end
