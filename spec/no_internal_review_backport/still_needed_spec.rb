# frozen_string_literal: true

# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', '..', 'spec', 'spec_helper')
)

# The theme backports mysociety/alaveteli#9777 (see
# lib/no_internal_review_patches.rb). Its view overrides would quietly hide
# later upstream changes to the same views, so fail once the host has it.
RSpec.describe 'the backport of mysociety/alaveteli#9777' do
  it 'is still needed, as the host does not define PublicBody#no_internal_review?' do
    host_model = Rails.root.join('app/models/public_body.rb').read

    expect(host_model).not_to include('def no_internal_review?'),
                              'This Alaveteli includes mysociety/alaveteli#9777: ' \
                              'delete the backport (see lib/no_internal_review_patches.rb).'
  end
end
