# frozen_string_literal: true

# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', '..', 'spec', 'spec_helper')
)

# Backported from mysociety/alaveteli#9777 (see lib/no_internal_review_patches.rb).
# View specs don't run the callback that puts the theme's views ahead of the
# host's, so this does it itself.
RSpec.describe 'request/_after_actions', type: :view do
  let(:info_request) { FactoryBot.create(:info_request) }

  let(:locals) do
    { info_request: info_request,
      track_thing: FactoryBot.create(:request_update_track, info_request: info_request),
      last_response: nil,
      show_owner_update_status_action: nil,
      show_other_user_update_status_action: nil }
  end

  before do
    controller.prepend_view_path(File.expand_path('../../lib/views', __dir__))
    allow(controller).to receive(:current_user).and_return(info_request.user)
  end

  it 'displays a link to request an internal review' do
    render partial: 'request/after_actions', locals: locals
    expect(rendered).to have_link('Request an internal review')
  end

  context 'when the authority has no internal review' do
    before do
      info_request.public_body.add_tag_if_not_already_present('no_internal_review')
    end

    it 'does not display a link to request an internal review' do
      render partial: 'request/after_actions', locals: locals
      expect(rendered).not_to have_link('Request an internal review')
    end
  end
end
