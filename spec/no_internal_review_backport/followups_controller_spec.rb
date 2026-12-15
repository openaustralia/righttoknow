# frozen_string_literal: true

# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', '..', 'spec', 'spec_helper')
)

# Backported from mysociety/alaveteli#9777 (see lib/no_internal_review_patches.rb).
RSpec.describe FollowupsController, type: :controller do
  let(:info_request) { FactoryBot.create(:info_request) }

  before { sign_in info_request.user }

  def new_followup_with_internal_review_param
    get :new, params: { request_url_title: info_request.url_title, internal_review: 1 }
  end

  it 'starts an internal review when asked' do
    new_followup_with_internal_review_param
    expect(assigns[:internal_review]).to eq true
  end

  context 'when the authority has no internal review' do
    before do
      info_request.public_body.add_tag_if_not_already_present('no_internal_review')
    end

    it 'ignores the internal_review param' do
      new_followup_with_internal_review_param
      expect(assigns[:internal_review]).to eq false
    end

    # Not in upstream: a hand-made request, not a link, so what_doing is sent
    # in the form fields.
    def internal_review_message
      { outgoing_message: { body: 'Please review this decision.',
                            what_doing: 'internal_review' } }
    end

    it 'sends a hand-made internal review as a normal followup' do
      post :create, params: {
        request_url_title: info_request.url_title
      }.merge(internal_review_message)

      expect(info_request.reload.outgoing_messages.last.what_doing)
        .to eq 'normal_sort'
    end

    it 'previews a hand-made internal review as a normal followup' do
      post :preview, params: {
        request_url_title: info_request.url_title
      }.merge(internal_review_message)

      expect(assigns[:internal_review]).to eq false
      expect(assigns[:outgoing_message].what_doing).to eq 'normal_sort'
    end
  end

  context 'when the authority has internal review' do
    it 'sends an internal review when asked' do
      post :create, params: {
        request_url_title: info_request.url_title,
        outgoing_message: { body: 'Please review this decision.',
                            what_doing: 'internal_review' }
      }

      expect(info_request.reload.outgoing_messages.last.what_doing)
        .to eq 'internal_review'
    end
  end
end
