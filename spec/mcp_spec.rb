# frozen_string_literal: true

# Exercises lib/mcp_controller.rb, routed in lib/config/custom-routes.rb.
#
# Real requests from the host's factories go through the real permission
# check, so "hidden" and "embargoed" here mean what they mean on the site.
#
# The mcp gem arrives through Gemfile.theme, which the host test bundle
# usually doesn't include, so the examples that speak the protocol only run
# where the gem is installed. The examples for RightToKnowMcp.request and for
# the off switch run everywhere.
#
# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', 'spec', 'spec_helper')
)

RSpec.describe RightToKnowMcp do
  describe '.request' do
    it 'returns what the .json request page renders for a public request' do
      info_request = FactoryBot.create(:info_request)
      expect(described_class.request(info_request.url_title).to_json)
        .to eq(info_request.json_for_api(true).to_json)
    end

    it 'returns nothing for a hidden request' do
      info_request = FactoryBot.create(:info_request, :hidden)
      expect(described_class.request(info_request.url_title)).to be_nil
    end

    it 'returns nothing for a request only its requester can see' do
      info_request = FactoryBot.create(:info_request, :requester_only)
      expect(described_class.request(info_request.url_title)).to be_nil
    end

    it 'returns nothing for an embargoed request' do
      info_request = FactoryBot.create(:info_request, :embargoed)
      expect(described_class.request(info_request.url_title)).to be_nil
    end

    it 'returns nothing when no request has that url_title' do
      expect(described_class.request('no_such_request')).to be_nil
    end
  end
end

RSpec.describe McpController, type: :controller do
  # A default stub is needed alongside the PROVIDE_MCP one, for the same reason
  # as in whatismyip_spec.rb: other filters read other settings.
  def stub_mcp_setting(enabled)
    allow(AlaveteliConfiguration).to receive(:get).and_call_original
    allow(AlaveteliConfiguration).to receive(:get)
      .with('PROVIDE_MCP', false).and_return(enabled)
  end

  def rpc(method, params = nil)
    message = { jsonrpc: '2.0', id: 1, method: method }
    message[:params] = params if params
    request.headers['Accept'] = 'application/json, text/event-stream'
    post :create, body: message.to_json, as: :json
  end

  def result
    response.parsed_body.fetch('result')
  end

  context 'when PROVIDE_MCP is off' do
    it 'is not found' do
      stub_mcp_setting(false)
      rpc('tools/list')
      expect(response).to have_http_status(:not_found)
    end
  end

  unless defined?(MCP)
    context 'when PROVIDE_MCP is on but the mcp gem is not installed' do
      it 'is not found' do
        stub_mcp_setting(true)
        rpc('tools/list')
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  if defined?(MCP)
    context 'when PROVIDE_MCP is on' do
      before { stub_mcp_setting(true) }

      it 'lists get_request as a read-only tool' do
        rpc('tools/list')
        tool = result.fetch('tools').sole
        expect(tool['name']).to eq('get_request')
        expect(tool['annotations']).to include('readOnlyHint' => true)
      end

      it 'returns a public request' do
        info_request = FactoryBot.create(:info_request)
        rpc('tools/call', name: 'get_request',
                          arguments: { url_title: info_request.url_title })
        expect(result['isError']).to be(false)
        expect(result.dig('content', 0, 'text'))
          .to eq(info_request.json_for_api(true).to_json)
      end

      it 'answers the same for a hidden request as for one that does not exist' do
        info_request = FactoryBot.create(:info_request, :hidden)

        rpc('tools/call', name: 'get_request',
                          arguments: { url_title: info_request.url_title })
        hidden = result

        rpc('tools/call', name: 'get_request',
                          arguments: { url_title: 'no_such_request' })

        expect(hidden['isError']).to be(true)
        expect(result).to eq(hidden)
      end

      it 'ignores who is signed in, so an owner cannot read their embargoed request here' do
        info_request = FactoryBot.create(:info_request, :embargoed)
        sign_in info_request.user
        rpc('tools/call', name: 'get_request',
                          arguments: { url_title: info_request.url_title })
        expect(response.body).not_to include(info_request.title)
      end

      it 'refuses a request for another host' do
        request.host = 'elsewhere.example'
        rpc('tools/list')
        expect(response).to have_http_status(:forbidden)
      end

      it 'tells a GET that only POST is allowed' do
        get :create
        expect(response).to have_http_status(:method_not_allowed)
      end
    end
  end
end
