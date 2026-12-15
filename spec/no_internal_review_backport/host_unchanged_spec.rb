# frozen_string_literal: true

# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', '..', 'spec', 'spec_helper')
)

# The backport copies these host views, and the host's text for a long overdue
# request, from Right To Know's Alaveteli (see lib/no_internal_review_patches.rb).
# The copies would hide any change an Alaveteli upgrade makes to them, so fail
# if the host's version is no longer the one they were copied from.
RSpec.describe 'the host files the backport of mysociety/alaveteli#9777 copies' do
  def fix
    'Re-port the copy from mysociety/alaveteli#9777 onto the new version, or ' \
      'delete the backport if this Alaveteli includes it ' \
      '(see lib/no_internal_review_patches.rb).'
  end

  # Git blob IDs, as `git hash-object <file>` gives them in the host checkout.
  {
    'app/views/request/_after_actions.html.erb' =>
      'f82b4b6e096049418a6a22c5fbaef2f74c4733bd',
    'app/views/alaveteli_pro/info_requests/_after_actions.html.erb' =>
      '1712b93fc3c51ee50a942d12ef508a2c46feaa37',
    'app/views/followups/_followup.html.erb' =>
      '47e25c968135948c906967051c64b70c052a76a8',
    'app/views/notification_mailer/info_requests/messages/_very_overdue.text.erb' =>
      'ea7748c694fc61c086a4cb3a9c3931c851052d71',
    'app/views/notification_mailer/info_request_batches/messages/_very_overdue.text.erb' =>
      'db3a8a21231f55ce335e1cee1ee061dd2457eda7',
    'app/views/notification_mailer/very_overdue_notification.text.erb' =>
      'ec0b99211db72d6f6688a1b1c96bc118269d0833',
    'app/views/request_mailer/very_overdue_alert.text.erb' =>
      'aea8d98a0051f732fa60340ac1a82517e153e1cc'
  }.each do |path, blob_id|
    it "hasn't changed #{path}" do
      content = Rails.root.join(path).binread
      actual = Digest::SHA1.hexdigest("blob #{content.bytesize}\0#{content}")
      expect(actual).to eq(blob_id), "The host's #{path} has changed. #{fix}"
    end
  end

  it "hasn't changed InfoRequestHelper#status_text_waiting_response_very_overdue" do
    source = Rails.root.join('app/helpers/info_request_helper.rb').read[
      /^  def status_text_waiting_response_very_overdue\b.*?^  end\n/m
    ]
    expect(Digest::SHA1.hexdigest(source.to_s))
      .to eq('42b2515a9927841fc4693422a543520184fcfb9e'),
          "The host's status_text_waiting_response_very_overdue has changed, " \
          "which lib/no_internal_review/info_request_helper.rb copies. #{fix}"
  end
end
