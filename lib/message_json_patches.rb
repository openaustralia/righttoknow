# frozen_string_literal: true

# JSON for a single message of a request, backported from the unmerged upstream
# change https://github.com/mysociety/alaveteli/pull/9873.
#
# Once Right To Know runs an Alaveteli release that includes that change, delete
# everything this backport added: this file, its `require` in
# lib/alavetelitheme.rb and spec/message_json_spec.rb. The spec fails as a
# reminder once the host has its own RequestMessagesController.
module MessageJson
  # Off unless a site turns it on, as upstream. `get` rather than a method,
  # because this host has no default for the setting.
  def self.enabled?
    AlaveteliConfiguration.get('ENABLE_MESSAGE_JSON', false)
  end
end
