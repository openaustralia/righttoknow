# frozen_string_literal: true

# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', '..', 'spec', 'spec_helper')
)

# Backported from mysociety/alaveteli#9777 (see lib/no_internal_review_patches.rb).
RSpec.describe InfoRequestHelper, '#status_text for a long overdue request', type: :helper do
  let(:info_request) { FactoryBot.create(:info_request) }

  before do
    allow(info_request).to receive(:calculate_status)
      .and_return('waiting_response_very_overdue')
  end

  it 'suggests complaining by internal review' do
    expect(helper.status_text(info_request)).to include('requesting an internal review')
  end

  context 'when the authority has no internal review' do
    before do
      info_request.public_body.add_tag_if_not_already_present('no_internal_review')
    end

    it 'does not suggest complaining by internal review' do
      text = helper.status_text(info_request)

      expect(text).to include('<strong>long overdue</strong>')
      expect(text).not_to include('internal review')
    end
  end
end
