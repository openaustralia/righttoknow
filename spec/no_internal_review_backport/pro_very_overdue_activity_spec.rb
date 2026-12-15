# frozen_string_literal: true

# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', '..', 'spec', 'spec_helper')
)

# Not in mysociety/alaveteli#9777 (see lib/no_internal_review_patches.rb).
RSpec.describe AlaveteliPro::ActivityList::VeryOverdue do
  include Rails.application.routes.url_helpers

  let(:event) { FactoryBot.create(:very_overdue_event) }
  let(:activity) { described_class.new(event) }

  it 'suggests an internal review' do
    expect(activity.call_to_action).to eq 'Request an internal review'
    expect(activity.call_to_action_url).to eq(
      new_request_followup_path(
        event.info_request.url_title, anchor: 'followup', internal_review: 1
      )
    )
  end

  context 'when the authority has no internal review' do
    before do
      event.info_request.public_body.add_tag_if_not_already_present('VIC')
    end

    it 'suggests a normal followup instead' do
      expect(activity.call_to_action).to eq 'Send a followup'
      expect(activity.call_to_action_url).to eq(
        new_request_followup_path(event.info_request.url_title, anchor: 'followup')
      )
    end
  end
end
