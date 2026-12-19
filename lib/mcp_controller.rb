# frozen_string_literal: true

# A Model Context Protocol (MCP, https://modelcontextprotocol.io) endpoint at
# /mcp, so that AI assistants have one sanctioned, read-only way to look up
# public requests instead of loading the HTML pages. Off by default. See
# "MCP endpoint" in README.md.
#
# The mcp gem arrives through Gemfile.theme, which only the server bundle
# merges in (see lib/sentry_config.rb for the same arrangement), so local
# development and the test bundle usually run without it. The endpoint is not
# found then, whatever PROVIDE_MCP says.
begin
  require 'mcp'
rescue LoadError
  nil
end

# What the MCP tools return. Plain Ruby with no reference to the mcp gem, so
# the specs cover it in a bundle that doesn't have the gem.
module RightToKnowMcp
  # One message for "no such request", "hidden", "requester only" and
  # "embargoed", so the answer never confirms that a request someone can't see
  # exists.
  NOT_PUBLIC = 'No public request has that url_title. The url_title is the ' \
               'last part of a request page address, after /request/.'

  # The hash that /request/<url_title>.json renders, or nil when a visitor who
  # isn't signed in couldn't see that request. Always checked as a guest, never
  # as whoever a session cookie on the HTTP request might belong to.
  def self.request(url_title)
    info_request = InfoRequest.find_by(url_title: url_title)
    return unless info_request && Ability.guest.can?(:read, info_request)

    info_request.json_for_api(true)
  end
end

if defined?(MCP)
  module RightToKnowMcp
    # The only tool so far. Add others beside it and to McpController::TOOLS.
    class GetRequest < MCP::Tool
      tool_name 'get_request'
      description 'Get one public Freedom of Information request made through ' \
                  'Right To Know: its title, status, authority, requester and ' \
                  'the list of events in its history. Returns the same data as ' \
                  'the request page address with .json added. It does not ' \
                  'include the text of the correspondence.'
      input_schema(
        properties: {
          url_title: {
            type: 'string',
            description: 'The last part of the request page address, for ' \
                         'example "example_request" from ' \
                         '/request/example_request.'
          }
        },
        required: ['url_title']
      )
      annotations(read_only_hint: true, destructive_hint: false,
                  idempotent_hint: true, open_world_hint: false)

      def self.call(url_title:, server_context: nil) # rubocop:disable Lint/UnusedMethodArgument
        # Every call is a POST to /mcp, so this line is the easy way to count
        # which tools are used and how often.
        Rails.logger.info("[mcp] get_request url_title=#{url_title.inspect}")

        found = RightToKnowMcp.request(url_title)
        return MCP::Tool::Response.new([{ type: 'text', text: NOT_PUBLIC }], error: true) unless found

        MCP::Tool::Response.new([{ type: 'text', text: found.to_json }])
      end
    end
  end
end

Rails.configuration.to_prepare do
  # ApplicationController is reloadable in development and this hand-defined
  # constant is not, so drop the stale one first. See the longer note in
  # lib/whatismyip_controller.rb (issue #1100).
  Object.send(:remove_const, :McpController) if Object.const_defined?(:McpController, false)

  # Answers every MCP message at /mcp. Not found unless PROVIDE_MCP is on and
  # the mcp gem is installed.
  # rubocop:disable Lint/ConstantDefinitionInBlock
  class McpController < ApplicationController
    # rubocop:enable Lint/ConstantDefinitionInBlock
    # raise: false so that an upstream rename of the html_response callback
    # degrades this action rather than failing to boot the whole application.
    skip_before_action :html_response, raise: false
    before_action :check_enabled

    TOOLS = defined?(MCP) ? [RightToKnowMcp::GetRequest].freeze : [].freeze

    # Every MCP message arrives here. The gem's transport reads the JSON-RPC
    # body and answers it; stateless, so there is no session to store and any
    # application server process can answer any call.
    def create
      status, headers, body = transport.handle_request(request)
      response.headers.merge!(headers)
      return head(status) if body.first.blank?

      render json: body.first, status: status
    end

    private

    def check_enabled
      head :not_found unless defined?(MCP) && AlaveteliConfiguration.get('PROVIDE_MCP', false)
    end

    def transport
      MCP::Server::Transports::StreamableHTTPTransport.new(
        server,
        stateless: true,
        # render buffers the whole body, so decline the open streams that
        # subscriptions/listen needs (the gem's Rails controller pattern).
        serve_subscriptions_listen: false,
        # The gem only answers requests whose Host header it expects.
        allowed_hosts: [AlaveteliConfiguration.domain]
      )
    end

    def server
      MCP::Server.new(
        name: 'righttoknow',
        title: AlaveteliConfiguration.site_name,
        version: '0.1.0',
        instructions: 'Read-only access to public Freedom of Information ' \
                      'requests on Right To Know. Prefer these tools to ' \
                      'loading the website pages.',
        tools: TOOLS
      )
    end
  end
end
