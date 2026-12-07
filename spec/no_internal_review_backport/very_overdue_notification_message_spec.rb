# frozen_string_literal: true

# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', '..', 'spec', 'spec_helper')
)

# Backported from mysociety/alaveteli#9777 (see lib/no_internal_review_patches.rb).
# View specs don't run the callback that puts the theme's views ahead of the
# host's, so this does it itself.
RSpec.describe 'notification_mailer/info_requests/messages/_very_overdue', type: :view do
  let(:info_request) { FactoryBot.create(:overdue_request) }

  before do
    controller.prepend_view_path(File.expand_path('../../lib/views', __dir__))
  end

  def render_message
    render partial: 'notification_mailer/info_requests/messages/very_overdue',
           locals: { info_request: info_request }
  end

  it 'suggests an internal review' do
    expect(render_message).to include('ask for an internal review')
  end

  it 'does not start with a blank line' do
    expect(render_message).to start_with(info_request.public_body.name)
  end

  context 'when the authority has no internal review' do
    before do
      info_request.public_body.add_tag_if_not_already_present('no_internal_review')
    end

    it 'does not suggest an internal review' do
      response = render_message
      expect(response).to include('Click on the link below to tell them')
      expect(response).not_to include('internal review')
    end
  end
end
