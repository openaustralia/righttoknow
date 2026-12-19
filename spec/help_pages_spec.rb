# frozen_string_literal: true

# Renders the theme's help pages through the real routes and views.
#
# If defined, ALAVETELI_TEST_THEME will be loaded in config/initializers/theme_loader
ALAVETELI_TEST_THEME = 'righttoknow'
require File.expand_path(
  File.join(File.dirname(__FILE__), '..', '..', '..', '..', 'spec', 'spec_helper')
)

RSpec.describe 'Help pages', type: :request do
  describe 'GET /help/contact' do
    before { get '/help/contact' }

    it 'shows the help sidebar' do
      expect(response.body).to include('id="right_column_flip"')
      expect(response.body).to include('<h2>Help pages</h2>')
    end

    it 'does not link the sidebar contact promo back to itself' do
      expect(response.body).not_to include('<h2 id="contact"')
    end

    it 'still shows the contact form' do
      expect(response.body).to include('name="contact[message]"')
      expect(response.body).to include('Send message to the charity')
    end
  end

  describe 'POST /help/contact with an empty form' do
    before { post '/help/contact', params: { submitted_contact_form: 1, contact: { name: '', email: '', subject: '', message: '' } } }

    it 're-renders the form inside the sidebar layout with the errors' do
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('id="right_column_flip"')
      expect(response.body).to include('name="contact[message]"')
    end
  end

  # The flag is stubbed because it is read from general.yml at boot, and the
  # help is meant to be hidden whenever it is off.
  describe 'GET /help/account_management with two factor authentication on' do
    before do
      allow(AlaveteliConfiguration).to receive(:enable_two_factor_auth).and_return(true)
      get '/help/account_management'
    end

    it 'renders the two factor authentication help' do
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('id="two_factor_authentication"')
      expect(response.body).to include('id="backup_codes"')
    end

    it 'says plainly that a lost authenticator cannot be recovered by email alone' do
      expect(response.body).to include('We cannot recover a lost authenticator by email alone.')
    end

    it 'links to the contact page and the settings page' do
      expect(response.body).to include('href="/help/contact"')
      expect(response.body).to include('href="/profile/two_factor"')
    end
  end

  describe 'with two factor authentication off' do
    before do
      allow(AlaveteliConfiguration).to receive(:enable_two_factor_auth).and_return(false)
    end

    it 'has no account management page' do
      get '/help/account_management'

      expect(response).to have_http_status(:not_found)
    end

    it 'leaves the sidebar link and the privacy line out' do
      get '/help/privacy'

      expect(response.body).not_to include('href="/help/account_management"')
      expect(response.body).not_to include('backup codes')
    end
  end

  describe 'the help sidebar with two factor authentication on' do
    it 'links to the account management page' do
      allow(AlaveteliConfiguration).to receive(:enable_two_factor_auth).and_return(true)

      get '/help/about'

      expect(response.body).to include('href="/help/account_management"')
    end
  end

  describe 'GET /help/about' do
    it 'keeps the sidebar contact promo on other help pages' do
      get '/help/about'

      expect(response.body).to include('<h2 id="contact"')
    end
  end

  describe 'GET /help/alaveteli' do
    before { get '/help/alaveteli' }

    it 'describes the software' do
      expect(response.body).to include('This website is powered by Alaveteli')
    end

    it 'does not offer to help set up Alaveteli elsewhere' do
      expect(response.body).not_to include('set up an Alaveteli website')
      expect(response.body).not_to include('hello@alaveteli.org')
    end
  end

  describe 'GET /help/alaveteli with a country_name' do
    before { get '/help/alaveteli', params: { country_name: 'Elsewhere' } }

    it 'does not ask whether people want a site in their country' do
      expect(response.body).not_to include('Would you like to see a website like this in your country?')
    end
  end

  # Authorities without internal review (see PublicBody#no_internal_review? in
  # lib/model_patches.rb).
  describe 'GET /help/unhappy' do
    it 'gives the general internal review advice without a request' do
      get '/help/unhappy'

      expect(response.body).to include('At the bottom of the relevant request page on')
      expect(response.body).to include('It should take no longer than 30 days.')
    end
  end

  describe 'GET /help/unhappy/:url_title' do
    def unhappy_page_for_body_tagged(tag)
      public_body = FactoryBot.create(:public_body, tag_string: tag)
      info_request = FactoryBot.create(:info_request, public_body: public_body)
      get "/help/unhappy/#{info_request.url_title}"
      response.body
    end

    it 'offers an internal review for a federal authority' do
      page = unhappy_page_for_body_tagged('federal')

      expect(page).to include('request-internal-review-action')
      expect(page).to include('It should take no longer than 30 days.')
      expect(page).to include('has done their internal review')
    end

    it 'points a request to an authority without internal review to external review' do
      page = unhappy_page_for_body_tagged('federal no_internal_review')

      expect(page).not_to include('request-internal-review-action')
      expect(page).to include("Internal review <strong>isn't available</strong> for")
      expect(page).to include('href="#complaining"')
      expect(page).to include('<strong>(not available for this authority)</strong>')
      expect(page).not_to include('It should take no longer than 30 days.')
      expect(page).not_to include('has done their internal review')
    end
  end
end
