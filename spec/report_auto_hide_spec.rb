# frozen_string_literal: true

# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(File.join(File.dirname(__FILE__), '..', '..', '..', '..', 'spec', 'spec_helper'))

# Reporting a request or annotation hides it until an administrator has
# reviewed it. See doc/adr/0008-reports-hide-items-pending-review.md (#1137).
shared_context 'with a reporter' do
  let(:reporter) { FactoryBot.create(:user) }
  let(:reason) { 'Contains personal information' }
end

def indexed_requests_matching(term)
  ActsAsXapian::Search
    .new([InfoRequestEvent], term, limit: 20).results
    .map { |result| result[:model].info_request }
end

# Records, for each Varnish purge job queued while the block runs, whether it was
# queued inside a real transaction. The host queues its own purge from the event
# it logs, inside the report's transaction, so it can run before the hide
# commits and let Varnish cache the still public page again. A purge queued
# after the commit is the one that matters.
def purge_jobs_queued_during
  queued = []
  allow(NotifyCacheJob).to receive(:perform_later).and_wrap_original do |original, item|
    transaction = ActiveRecord::Base.connection.current_transaction
    queued << { item: item, inside_transaction: transaction.joinable? }
    original.call(item)
  end
  yield
  queued
end

RSpec.describe InfoRequest do
  include ActiveJob::TestHelper
  include_context 'with a reporter'
  let(:info_request) { FactoryBot.create(:info_request) }

  it 'hides a normal request with the pending review reason' do
    info_request.report!(reason, 'Please check', reporter)
    info_request.reload

    expect(info_request.prominence).to eq('hidden')
    expect(info_request.prominence_reason)
      .to eq(ReportPendingReview::REQUEST_REASON)
  end

  it 'hides a backpage request' do
    info_request.update!(prominence: 'backpage')
    info_request.report!(reason, '', reporter)

    expect(info_request.reload.prominence).to eq('hidden')
  end

  it 'still queues the request for administrators' do
    info_request.report!(reason, '', reporter)
    info_request.reload

    expect(info_request.attention_requested).to be true
    expect(info_request.described_state).to eq('attention_requested')
    expect(info_request.info_request_events.pluck(:event_type))
      .to include('report_request')
  end

  it 'queues a search index update so the request leaves search quickly' do
    expect { info_request.report!(reason, '', reporter) }
      .to have_enqueued_job(ReindexReportedItemJob).on_queue('xapian')
  end

  it 'takes the request out of search results once the index job runs' do
    request = FactoryBot.create(:info_request, title: 'Zebraquill kiln audit')
    update_xapian_index
    expect(indexed_requests_matching('zebraquill')).to include(request)

    perform_enqueued_jobs { request.report!(reason, '', reporter) }

    expect(indexed_requests_matching('zebraquill')).not_to include(request)
  end

  describe 'clearing the Varnish cache' do
    # There is no Varnish in the specs, and NotifyCacheJob only queues itself
    # when this global setting is present, so the setting is stubbed.
    before do
      allow(AlaveteliConfiguration).to receive(:varnish_hosts)
        .and_return(['127.0.0.1'])
    end

    it 'queues a purge for the request after the hide has committed' do
      queued = purge_jobs_queued_during { info_request.report!(reason, '', reporter) }
      mine = queued.select { |purge| purge[:item] == info_request }

      expect(mine.last[:inside_transaction]).to be false
    end
  end

  it 'leaves a request an administrator already restricted alone' do
    info_request.update!(prominence: 'requester_only',
                         prominence_reason: 'Admin reason')
    info_request.report!(reason, '', reporter)
    info_request.reload

    expect(info_request.prominence).to eq('requester_only')
    expect(info_request.prominence_reason).to eq('Admin reason')
    expect(info_request.attention_requested).to be true
  end
end

RSpec.describe Comment do
  include_context 'with a reporter'
  let(:info_request) { FactoryBot.create(:info_request) }
  let(:comment) do
    FactoryBot.create(:visible_comment, info_request: info_request)
  end

  it 'hides the annotation and marks it pending review' do
    comment.report!(reason, '', reporter)
    comment.reload

    expect(comment).to be_hidden
    expect(comment.attention_requested).to be true
    expect(comment).to be_pending_review
  end

  describe 'clearing the Varnish cache' do
    # See the matching example for requests above.
    before do
      allow(AlaveteliConfiguration).to receive(:varnish_hosts)
        .and_return(['127.0.0.1'])
    end

    it 'queues a purge for the annotation after the hide has committed' do
      queued = purge_jobs_queued_during { comment.report!(reason, '', reporter) }
      mine = queued.select { |purge| purge[:item] == comment }

      expect(mine).not_to be_empty
      expect(mine.last[:inside_transaction]).to be false
    end
  end

  it 'queues a search index update' do
    expect { comment.report!(reason, '', reporter) }
      .to have_enqueued_job(ReindexReportedItemJob).on_queue('xapian')
  end

  it 'logs the hide for the admin timeline' do
    comment.report!(reason, '', reporter)

    expect(info_request.info_request_events.pluck(:event_type))
      .to include('report_comment', 'hide_comment')
  end

  it 'is no longer pending once an administrator clears the flag' do
    comment.report!(reason, '', reporter)
    comment.update!(attention_requested: false)

    expect(comment).not_to be_pending_review
  end

  it 'does not treat an unreported hidden annotation as pending' do
    hidden = FactoryBot.create(:hidden_comment, info_request: info_request)

    expect(hidden).not_to be_pending_review
  end

  it 'shows the event so the page can render a placeholder' do
    event = FactoryBot.create(:comment_event, comment: comment)
    comment.report!(reason, '', reporter)

    expect(event.reload.visible).to be true
  end

  it 'keeps an administrator-hidden annotation out of the page' do
    hidden = FactoryBot.create(:hidden_comment, info_request: info_request)
    event = FactoryBot.create(:comment_event, comment: hidden)

    expect(event.visible).to be false
  end
end

RSpec.describe ReportsController, type: :controller do
  include_context 'with a reporter'
  before { sign_in reporter }

  it 'hides a reported request' do
    info_request = FactoryBot.create(:info_request)
    post :create, params: { request_url_title: info_request.url_title,
                            reason: 'Vexatious' }

    expect(info_request.reload.prominence).to eq('hidden')
  end

  it 'hides a reported annotation' do
    comment = FactoryBot.create(:visible_comment)
    post :create, params: { request_url_title: comment.info_request.url_title,
                            comment_id: comment.id,
                            reason: 'Vexatious annotation' }

    expect(comment.reload).to be_hidden
  end

  context 'when a report is recorded' do
    let(:info_request) { FactoryBot.create(:info_request) }
    let(:request_params) do
      { request_url_title: info_request.url_title, reason: 'Vexatious',
        message: 'Private words from the reporter' }
    end
    let(:annotation_params) do
      comment = FactoryBot.create(:visible_comment, info_request: info_request)
      request_params.merge(comment_id: comment.id,
                           reason: 'Vexatious annotation')
    end

    it 'sends a request reporter to the thank-you page, not the item' do
      post :create, params: request_params

      expect(response).to redirect_to(
        request_report_thanks_path(info_request.url_title)
      )
    end

    it 'keeps the thank-you page for an annotation tied to that annotation' do
      post :create, params: annotation_params

      expect(response).to redirect_to(
        request_report_thanks_path(info_request.url_title,
                                   comment_id: annotation_params[:comment_id])
      )
    end

    it 'keeps the reporter message out of the redirect address' do
      post :create, params: request_params

      expect(response.location).not_to include('Private')
    end

    it 'keeps the host behaviour when there is no reason' do
      post :create, params: request_params.merge(reason: '')

      expect(response).to have_http_status(:ok)
      expect(flash[:error]).to match(/choose a reason/i)
      expect(info_request.reload.prominence).to eq('normal')
    end

    it 'keeps the host behaviour for a request already reported' do
      info_request.report!('Vexatious', '', reporter)
      post :create, params: request_params

      expect(response).to redirect_to(show_request_path(info_request.url_title))
      expect(flash[:notice]).to match(/already been reported/)
    end

    it 'keeps the host behaviour when signed out' do
      sign_in(nil)
      post :create, params: request_params

      expect(response).to redirect_to(show_request_path(info_request.url_title))
      expect(flash[:notice]).to match(/need to be logged in/)
      expect(info_request.reload.prominence).to eq('normal')
    end
  end

  describe 'GET #thanks' do
    render_views

    let(:info_request) { FactoryBot.create(:info_request) }
    let(:page) { Nokogiri::HTML(response.body) }
    let(:content_links) do
      page.css('#left_column a').map { |link| link['href'] }
    end

    it 'thanks the reporter of a request' do
      get :thanks, params: { request_url_title: info_request.url_title }

      expect(response).to have_http_status(:ok)
      expect(page.at_css('#left_column h1').text).to eq('Thank you for your report')
      expect(page.at_css('#report_thanks').text)
        .to match(/this request is now hidden while an administrator reviews it/)
    end

    it 'does not link to the now hidden request, only to browse requests' do
      get :thanks, params: { request_url_title: info_request.url_title }

      expect(content_links).to eq([requests_path])
    end

    it 'thanks the reporter of an annotation and links back to the request' do
      comment = FactoryBot.create(:visible_comment, info_request: info_request)
      get :thanks, params: { request_url_title: info_request.url_title,
                             comment_id: comment.id }

      expect(page.at_css('#report_thanks').text)
        .to match(/this annotation is now hidden while an administrator/)
      expect(content_links)
        .to eq([show_request_path(info_request.url_title), requests_path])
    end

    it 'is a not found for a request that does not exist' do
      expect { get :thanks, params: { request_url_title: 'no_such_request' } }
        .to raise_error(ActiveRecord::RecordNotFound)
    end
  end
end

RSpec.describe RequestController, type: :controller do
  include_context 'with a reporter'
  render_views

  let(:info_request) { FactoryBot.create(:info_request) }
  let!(:comment) do
    FactoryBot.create(:visible_comment, info_request: info_request,
                                        body: 'Sensitive annotation text')
  end

  before do
    FactoryBot.create(:comment_event, comment: comment)
    comment.report!('Vexatious annotation', '', reporter)
  end

  it 'shows a placeholder, never the annotation body, in HTML' do
    get :show, params: { url_title: info_request.url_title }

    expect(response.body).to include('pending review by an administrator')
    expect(response.body).not_to include('Sensitive annotation text')
  end

  # The plain-text request view renders this same partial for each comment.
  it 'shows a placeholder, never the annotation body, in plain text' do
    # Real controllers get the theme's view path from a before_action in
    # alavetelitheme.rb; ApplicationController.render does not run it.
    original_paths = ApplicationController.view_paths
    ApplicationController.prepend_view_path(
      File.expand_path('../lib/views', __dir__)
    )
    begin
      text = ApplicationController.render(
        partial: 'comments/single_comment',
        formats: [:text],
        locals: { comment: comment.reload }
      )
    ensure
      ApplicationController.view_paths = original_paths
    end

    expect(text).to include('pending review by an administrator')
    expect(text).not_to include('Sensitive annotation text')
  end

  describe 'the Admin link on the placeholder' do
    let(:annotation_links) do
      page = Nokogiri::HTML(response.body)
      page.css("#comment-#{comment.id} a").map { |link| link['href'] }
    end

    it 'is shown to an administrator so they can resolve it' do
      sign_in FactoryBot.create(:admin_user)
      get :show, params: { url_title: info_request.url_title }

      expect(annotation_links).to include(edit_admin_comment_path(comment))
    end

    it 'is not shown to anyone else' do
      get :show, params: { url_title: info_request.url_title }

      expect(annotation_links).to be_empty
    end
  end
end

# The request page is a nested grid row with a negative left margin, so
# content has to sit in the standard row and column or it touches the screen
# edge on a phone. The host's "removed" page does not, so the theme wraps it.
RSpec.describe RequestController, type: :controller do
  render_views

  let(:page) { Nokogiri::HTML(response.body) }

  it 'wraps the hidden request page in the standard column' do
    info_request = FactoryBot.create(:info_request, prominence: 'hidden',
                                                    prominence_reason: 'Because')
    get :show, params: { url_title: info_request.url_title }

    expect(response).to have_http_status(:forbidden)
    expect(page.at_css('#left_column h1').text).to eq('Request has been removed')
    expect(page.at_css('#left_column').text).to include('Because')
  end
end

RSpec.describe ReindexReportedItemJob do
  include ActiveJob::TestHelper

  it 'runs on the xapian queue, which Sidekiq limits to one worker' do
    expect(described_class.new.queue_name).to eq('xapian')
  end

  # A Xapian write lock held by the cron index update is not something a spec
  # can construct, so the failure is stubbed. The cron run every five minutes
  # is the backstop, so giving up must not raise.
  it 'gives up quietly after repeated failures' do
    allow(ActsAsXapian).to receive(:update_index).and_raise('index busy')

    expect { perform_enqueued_jobs { described_class.perform_later } }
      .not_to raise_error
  end
end
