# frozen_string_literal: true

# JSON for a single message of a request, backported from the unmerged upstream
# change https://github.com/mysociety/alaveteli/pull/9873.
#
# Once Right To Know runs an Alaveteli release that includes that change, delete
# everything this backport added: this file, its `require` in
# lib/alavetelitheme.rb, its routes in lib/config/custom-routes.rb and
# spec/message_json_spec.rb. In lib/views/help/api.html.erb, swap
# `MessageJson.enabled?` for `AlaveteliConfiguration.enable_message_json`. The
# spec fails as a reminder once the host has its own RequestMessagesController.
#
# Differs from upstream only where this Alaveteli is older: messages can't be
# erased yet, and the robots header is set here because the host has no shared
# method for it.
module MessageJson
  # Off unless a site turns it on, as upstream. `get` rather than a method,
  # because this host has no default for the setting.
  def self.enabled?
    AlaveteliConfiguration.get('ENABLE_MESSAGE_JSON', false)
  end

  def self.routes
    Rails.application.routes.url_helpers
  end

  # The message's place on its request page
  def self.page_url(message, anchor)
    routes.show_request_url(message.info_request.url_title, host: AlaveteliConfiguration.domain, anchor: anchor)
  end

  # Links each message event, in the request JSON and the feeds, to its message
  module EventJson
    def json_for_api(...)
      return super unless MessageJson.enabled?
      return super unless is_incoming_message? || is_outgoing_message?

      super.merge(message_url: message_json_url)
    end

    # Where to get the text of this event's message. Built from the ids alone,
    # so that listing events doesn't load every message. The URL checks access.
    def message_json_url
      options = { host: AlaveteliConfiguration.domain, format: 'json' }

      if is_incoming_message?
        MessageJson.routes.request_incoming_message_url(info_request.url_title, incoming_message_id, options)
      else
        MessageJson.routes.request_outgoing_message_url(info_request.url_title, outgoing_message_id, options)
      end
    end
  end

  # Only includes what a signed out visitor can read on the request page
  module IncomingMessageJson
    def json_for_api
      {
        id: id,
        url: MessageJson.page_url(self, "incoming-#{id}"),
        sent_at: sent_at,
        from_name: safe_from_name,
        body: body_for_api,
        attachments: public_attachments.map(&:json_for_api)
      }
    end

    private

    # Includes quoted sections, as anyone can expand them on the request page
    def body_for_api
      return '' if Ability.guest.cannot?(:read, get_main_body_text_part)

      get_main_body_text_unfolded.strip
    rescue FoiAttachment::MissingAttachment
      ''
    end

    def public_attachments
      get_attachments_for_display.select { |a| Ability.guest.can?(:read, a) }
    end
  end

  # Only includes what a signed out visitor can read on the request page
  module OutgoingMessageJson
    def json_for_api
      {
        id: id,
        url: MessageJson.page_url(self, "outgoing-#{id}"),
        message_type: message_type,
        what_doing: what_doing,
        last_sent_at: last_sent_at,
        from_name: safe_from_name,
        body: get_body_for_text_display
      }
    end
  end

  # An attachment's details and download link
  module AttachmentJson
    def json_for_api
      {
        id: id,
        filename: display_filename,
        content_type: content_type,
        display_size: display_size,
        url: MessageJson.routes.get_attachment_url(
          host: AlaveteliConfiguration.domain,
          request_url_title: info_request.url_title,
          incoming_message_id: incoming_message_id,
          part: url_part_number,
          file_name: display_filename
        )
      }
    end

    def cached_urls
      super + [info_request.cached_messages_pattern]
    end
  end

  # Clears the JSON from Varnish whenever the request page is cleared
  module RequestCachedUrls
    def cached_urls
      super + [cached_messages_pattern]
    end

    # Matches the JSON of every message in this request
    def cached_messages_pattern
      "^#{request_path(self)}/(incoming|outgoing)/[0-9]+\\.json"
    end
  end

  # Clears each request from Varnish once its stored text is cleared. The host
  # only does so for a censor rule on one request, and may do it too early.
  module ExpireJobPurge
    def perform(object, method = nil)
      super
      NotifyCacheJob.perform_later(object) if object.is_a?(InfoRequest) && MessageJson.enabled?
    end
  end
end

Rails.configuration.to_prepare do
  {
    InfoRequestEvent => MessageJson::EventJson,
    IncomingMessage => MessageJson::IncomingMessageJson,
    OutgoingMessage => MessageJson::OutgoingMessageJson,
    FoiAttachment => MessageJson::AttachmentJson,
    InfoRequest => MessageJson::RequestCachedUrls,
    InfoRequestExpireJob => MessageJson::ExpireJobPurge
  }.each do |klass, patch|
    klass.prepend(patch) unless klass.ancestors.include?(patch)
  end

  # See whatismyip_controller.rb for why the old constant is dropped first
  Object.send(:remove_const, :RequestMessagesController) if Object.const_defined?(:RequestMessagesController, false)

  # Serves the individual messages of a request as JSON.
  #
  # Only serves what a signed out visitor can read on the request page, so the
  # response is the same for everyone and safe to cache.
  # rubocop:disable Lint/ConstantDefinitionInBlock
  class RequestMessagesController < ApplicationController
    # rubocop:enable Lint/ConstantDefinitionInBlock

    # Varnish won't cache a response that sets the locale cookie
    skip_before_action :html_response, :store_gettext_locale

    before_action :check_message_json_config
    before_action :find_info_request

    def incoming
      render_message @info_request.incoming_messages.find(params[:id])
    end

    def outgoing
      render_message @info_request.outgoing_messages.find(params[:id])
    end

    private

    def check_message_json_config
      raise ActiveRecord::RecordNotFound, 'Page not enabled' unless MessageJson.enabled?
    end

    def find_info_request
      @info_request = InfoRequest.find_by!(url_title: params[:request_url_title])
    end

    def render_message(message)
      headers['X-Robots-Tag'] = 'noindex, nofollow'
      return render_hidden unless Ability.guest.can?(:read, message)

      medium_cache
      render json: message.json_for_api
    end
  end
end
