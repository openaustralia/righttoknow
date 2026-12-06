# frozen_string_literal: true

# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(File.join(File.dirname(__FILE__), '..', '..', '..', '..', 'spec', 'spec_helper'))

# The theme defines PublicBody#no_internal_review? (see lib/model_patches.rb),
# which Alaveteli uses to stop offering internal reviews.
RSpec.describe PublicBody, '#no_internal_review?' do
  def body_tagged(tag)
    FactoryBot.create(:public_body, tag_string: tag)
  end

  it 'is true for a Victorian authority' do
    expect(body_tagged('VIC').no_internal_review?).to be true
  end

  it 'is true for an ACT authority' do
    expect(body_tagged('ACT').no_internal_review?).to be true
  end

  %w[federal NSW NT QLD SA TAS WA].each do |tag|
    it "is false for a #{tag} authority" do
      expect(body_tagged(tag).no_internal_review?).to be false
    end
  end

  it 'is false for an authority with no jurisdiction tag' do
    expect(body_tagged('').no_internal_review?).to be false
  end

  it "is true for any authority with Alaveteli's no_internal_review tag" do
    expect(body_tagged('federal no_internal_review').no_internal_review?).to be true
  end
end
