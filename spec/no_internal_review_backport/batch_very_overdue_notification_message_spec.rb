# frozen_string_literal: true

# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', '..', 'spec', 'spec_helper')
)

# Backported from mysociety/alaveteli#9777 (see lib/no_internal_review_patches.rb).
# View specs don't run the callback that puts the theme's views ahead of the
# host's, so this does it itself.
RSpec.describe 'notification_mailer/info_request_batches/messages/_very_overdue',
               type: :view do
  let(:batch) do
    batch = FactoryBot.create(:info_request_batch,
                              public_bodies: FactoryBot.create_list(:public_body, 2))
    batch.create_batch!
    batch
  end

  let(:notifications) do
    batch.info_requests.order(:created_at).map do |info_request|
      event = FactoryBot.create(:very_overdue_event, info_request: info_request)
      FactoryBot.create(:daily_notification, info_request_event: event)
    end
  end

  before do
    controller.prepend_view_path(File.expand_path('../../lib/views', __dir__))
  end

  def render_message
    render partial: 'notification_mailer/info_request_batches/messages/very_overdue',
           locals: { notifications: notifications }
  end

  def tag_no_internal_review(notification)
    public_body = notification.info_request_event.info_request.public_body
    public_body.add_tag_if_not_already_present('no_internal_review')
  end

  it 'suggests internal reviews' do
    expect(render_message).to include('ask for internal reviews')
  end

  context 'when only some authorities have no internal review' do
    before { tag_no_internal_review(notifications.first) }

    it 'still suggests internal reviews' do
      expect(render_message).to include('ask for internal reviews')
    end
  end

  context 'when no authority has internal review' do
    before { notifications.each { |n| tag_no_internal_review(n) } }

    it 'does not suggest internal reviews' do
      response = render_message
      expect(response).to include('respond with the following links.')
      expect(response).not_to include('internal review')
    end
  end
end
