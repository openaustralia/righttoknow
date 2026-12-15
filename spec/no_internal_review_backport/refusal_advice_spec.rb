# frozen_string_literal: true

# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', '..', 'spec', 'spec_helper')
)

# Backported from mysociety/alaveteli#9777 (see lib/no_internal_review_patches.rb).
RSpec.describe RefusalAdvice do
  subject(:actions) { described_class.new(data, info_request: info_request).actions }

  let(:data) do
    { foi: { actions: [
      { id: 'review', target: { internal: 'internal_review' } },
      { id: 'reply', target: { internal: 'followup' } }
    ] } }
  end

  let(:info_request) do
    double(legislation: double(to_sym: :foi),
           public_body: double(no_internal_review?: no_internal_review))
  end

  context 'when the authority has internal review' do
    let(:no_internal_review) { false }

    it 'includes internal review actions' do
      expect(actions.map(&:id)).to eq(%w[review reply])
    end
  end

  context 'when the authority has no internal review' do
    let(:no_internal_review) { true }

    it 'leaves out internal review actions' do
      expect(actions.map(&:id)).to eq(['reply'])
    end
  end
end
