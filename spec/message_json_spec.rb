# frozen_string_literal: true

# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(File.join(File.dirname(__FILE__), '..', '..', '..', '..', 'spec', 'spec_helper'))

# JSON for a single message, backported from mysociety/alaveteli#9873.
# See lib/message_json_patches.rb.
RSpec.describe 'JSON for a single message', type: :request do
  it 'is still needed, as the host does not have its own' do
    host_controller = Rails.root.join('app/controllers/request_messages_controller.rb')

    expect(host_controller).not_to exist,
                                   'This Alaveteli includes mysociety/alaveteli#9873: ' \
                                   'delete the backport (see lib/message_json_patches.rb).'
  end
end
