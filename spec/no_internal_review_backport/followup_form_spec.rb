# frozen_string_literal: true

# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', '..', 'spec', 'spec_helper')
)

# Backported from mysociety/alaveteli#9777 (see lib/no_internal_review_patches.rb).
# View specs don't run the callback that puts the theme's views ahead of the
# host's, so this does it itself.
RSpec.describe 'followups/_followup', type: :view do
  let(:info_request) { FactoryBot.create(:info_request) }

  before do
    controller.prepend_view_path(File.expand_path('../../lib/views', __dir__))
    assign :info_request, info_request
    assign :internal_review, false
    assign :outgoing_message, OutgoingMessage.new(info_request: info_request)
    assign :is_owning_user, true
    assign :refusal_advice, RefusalAdvice.default(info_request)
  end

  def render_form
    render partial: 'followups/followup', locals: { incoming_message: nil }
  end

  it 'offers an internal review' do
    render_form
    expect(rendered).to have_content 'What are you doing?'
    expect(rendered).to have_field 'internal_review'
  end

  context 'when the authority has no internal review' do
    before do
      info_request.public_body.add_tag_if_not_already_present('no_internal_review')
    end

    it 'does not offer an internal review' do
      render_form
      expect(rendered).not_to have_field 'internal_review'
    end

    it 'does not ask, as a normal followup is the only option left' do
      render_form
      expect(rendered).not_to have_content 'What are you doing?'
      expect(rendered).to have_field 'outgoing_message[what_doing]',
                                     type: 'hidden', with: 'normal_sort'
    end
  end
end
