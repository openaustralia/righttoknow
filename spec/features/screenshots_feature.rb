# frozen_string_literal: true

# Regenerates the four screenshots on the Pro page (/pro). It is not named
# _spec.rb, so a default rspec run skips it. See "Refreshing the Pro page
# screenshots" in README.md for the full steps. In short, from the root of the
# host Alaveteli directory:
#
# $ bundle exec rspec lib/themes/righttoknow/spec/features/screenshots_feature.rb
#
# This needs, in the host app only (none of it is committed):
# * `gem 'selenium-webdriver'` and `gem 'timecop'` in the Gemfile's test group.
#   Selenium Manager downloads Chrome and chromedriver on first use.
# * ImageMagick's `convert` on the PATH, to turn the PNG into a JPEG.
# * The system libraries Chrome needs, if it runs in a container.
# * These config/general.yml values matching production, as the header and
#   footer show them: SITE_NAME, PRO_SITE_NAME and ENABLE_ALAVETELI_PRO.

# This tells config/initializers/theme_loader.rb to load the theme
ALAVETELI_TEST_THEME = 'righttoknow'

require File.expand_path('spec/spec_helper')
require File.expand_path('spec/integration/alaveteli_dsl')

# The size the Pro page images have always had.
SCREENSHOT_WIDTH = 1280
SCREENSHOT_HEIGHT = 966

# Capybara 3.40.0 ends every example by asking Chrome to clear data for the
# origin '*', and Chrome 159 rejects that with "* is not a valid URL", failing
# the example after its screenshot was taken. Skip only that call: cookies are
# still cleared by the call before it, and this browser only lives for this run.
module SkipChromeWildcardStorageClear
  private

  def execute_cdp(cmd, params = {})
    return if cmd == 'Storage.clearDataForOrigin' && params[:origin] == '*'

    super
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(SkipChromeWildcardStorageClear)

module ProScreenshotSupport
  # Real local councils, named as they are on Right To Know, with the tag that
  # gives each its state's response deadline. The batch is the one in the batch
  # list screenshot.
  BATCH_COUNCILS = {
    'Byron Shire Council' => 'NSW', 'Adelaide City Council' => 'SA', 'Brisbane City Council' => 'QLD',
    'Hobart City Council' => 'TAS', 'Launceston City Council' => 'TAS', 'City of Darwin Council' => 'NT',
    'Wollongong City Council' => 'NSW', 'Newcastle City Council' => 'NSW', 'Cairns Regional Council' => 'QLD',
    'Townsville City Council' => 'QLD', 'Gold Coast City Council' => 'QLD', 'Greater Geelong City Council' => 'VIC'
  }.freeze

  # What searching for "council" finds on the batch selection screenshot.
  SEARCHABLE_COUNCILS = {
    'Darebin City Council' => 'VIC', 'Yarra City Council' => 'VIC', 'Glenorchy City Council' => 'TAS',
    'Kingborough Council' => 'TAS', 'Penrith City Council' => 'NSW', 'Randwick City Council' => 'NSW',
    'Waverley Council' => 'NSW', 'Inner West Council' => 'NSW', 'Tweed Shire Council' => 'NSW',
    'Lismore City Council' => 'NSW', 'Ipswich City Council' => 'QLD', 'Logan City Council' => 'QLD',
    'Moreton Bay Regional Council' => 'QLD', 'Orange City Council' => 'NSW', 'Cessnock City Council' => 'NSW',
    'Blue Mountains City Council' => 'NSW', 'Ballina Shire Council' => 'NSW', 'Bega Valley Shire Council' => 'NSW',
    'Clarence Valley Council' => 'NSW'
  }.freeze

  def create_authorities(names_and_tags)
    names_and_tags.map { |name, tag| FactoryBot.create(:public_body, name: name, tag_string: tag) }
  end

  # A batch to 12 councils where two have replied with the information, one
  # wants clarification and the rest are still waiting.
  def create_refugee_batch(user)
    batch = FactoryBot.build(:info_request_batch, :embargoed, user: user, title: 'Refugee housing provision 2020')
    batch.info_requests = create_authorities(BATCH_COUNCILS).each_with_index.map do |body, i|
      traits = [%i[with_incoming successful], %i[with_incoming successful],
                %i[with_incoming waiting_clarification]][i] || []
      FactoryBot.create(:info_request, :embargoed, *traits, user: user, public_body: body)
    end
    batch.info_requests.each do |request|
      request.info_request_events = [FactoryBot.build(:sent_event, info_request: request)]
    end
    batch.public_bodies = batch.info_requests.map(&:public_body)
    batch.sent_at = Time.zone.now
    batch.save!
  end

  # Capybara's default JavaScript driver is Firefox, and the host doesn't set
  # one. Headless Chrome also runs as root in a container only with
  # --no-sandbox.
  def use_screenshot_browser
    Capybara.register_driver :pro_screenshots do |app|
      options = Selenium::WebDriver::Chrome::Options.new
      options.add_argument('--headless=new')
      options.add_argument('--no-sandbox')
      options.add_argument('--disable-dev-shm-usage')
      options.add_argument('--hide-scrollbars')
      options.add_argument("--window-size=#{SCREENSHOT_WIDTH},#{SCREENSHOT_HEIGHT}")
      Capybara::Selenium::Driver.new(app, browser: :chrome, options: options)
    end
    Capybara.current_driver = :pro_screenshots
    @previous_javascript_driver = Capybara.javascript_driver
    Capybara.javascript_driver = :pro_screenshots
  end

  def screenshot(name)
    # Headless Chrome counts part of --window-size as browser chrome, which
    # leaves a viewport shorter than asked for (766 instead of 966). Set the
    # viewport itself.
    page.driver.browser.execute_cdp('Emulation.setDeviceMetricsOverride',
                                    width: SCREENSHOT_WIDTH, height: SCREENSHOT_HEIGHT,
                                    deviceScaleFactor: 1, mobile: false)
    png = File.join(Dir.tmpdir, "#{name}.png")
    page.save_screenshot(png)
    jpg = File.join(Rails.root, 'lib', 'themes', ALAVETELI_TEST_THEME, 'app', 'assets', 'images', 'alaveteli-pro',
                    "#{name}.jpg")
    system('convert', png, '-quality', '85', jpg, exception: true)
  ensure
    FileUtils.rm_f(png) if png
  end
end

describe 'Take Pro marketing screenshots', js: true do
  include ProScreenshotSupport

  before do
    # Allow connections to selenium
    WebMock.disable_net_connect!(allow_localhost: true)
    Capybara.server = :webrick
    use_screenshot_browser

    # For some reasons the tests override the locales set in the configuration
    # So, set the locale explicitly here so we don't get the menu at the top
    # of the screen
    AlaveteliLocalization.set_locales('en', 'en')
  end

  after { Capybara.javascript_driver = @previous_javascript_driver }

  let(:pro_user) { FactoryBot.create(:pro_user, name: 'Alex Example') }
  # Sign in only once the back-dated records exist. The host drops a session
  # whose timestamp is over three hours old, and any request the browser makes
  # while time is frozen in the past rewrites that timestamp.
  # `login` returns before the redirect after signing in has finished, and that
  # redirect would otherwise override the page the example visits next.
  let(:pro_user_session) do
    login(pro_user).tap do |session|
      using_session(session) { expect(page).to have_content(pro_user.name.split.first) }
    end
  end
  let!(:public_body) { FactoryBot.create(:public_body, name: 'example') }
  let(:kingston) do
    FactoryBot.create(:public_body, name: 'Queensland Metro North Hospital and Health Service', tag_string: 'QLD')
  end
  let(:kent) { FactoryBot.create(:public_body, name: 'NSW Police Force', tag_string: 'NSW') }
  let(:defence) { FactoryBot.create(:public_body, name: 'Department of Defence', tag_string: 'federal') }
  let(:stirling) { FactoryBot.create(:public_body, name: 'Byron Shire Council', tag_string: 'NSW') }
  let(:southwark) { FactoryBot.create(:public_body, name: 'Adelaide City Council', tag_string: 'SA') }

  it 'Pro screenshots' do
    # Relative to today, so the activity list reads "about 1 hour ago" and
    # recent dates rather than a date that already looks old.
    now = Time.current

    Timecop.freeze(now - 5.days) do
      FactoryBot.create(:info_request, :embargoed, :overdue, user: pro_user)
      45.times do
        FactoryBot.create(:info_request, :embargoed, :very_overdue, user: pro_user)
      end
      6.times do
        FactoryBot.create(:info_request, :embargoed, :with_incoming, :awaiting_description, user: pro_user)
      end
      4.times do
        FactoryBot.create(:info_request, :embargoed, :with_incoming, :waiting_clarification, user: pro_user)
      end
      5.times do
        FactoryBot.create(:info_request, :embargoed, :with_incoming, :successful, user: pro_user)
      end
      6.times do
        FactoryBot.create(:info_request, :embargo_expiring, :with_incoming, :successful, user: pro_user)
      end
      5.times do
        FactoryBot.create(:info_request, :embargoed, :with_incoming, :attention_requested, user: pro_user)
      end
      15.times do
        FactoryBot.create(:draft_info_request, user: pro_user)
      end
      5.times do
        r = FactoryBot.create(:info_request, :embargoed, user: pro_user)
        r.info_request_events.first.update(created_at: 2.days.ago)
      end
    end

    Timecop.freeze(now - 2.days) do
      FactoryBot.create(:info_request, :embargoed, user: pro_user, title: 'Bypass costings', public_body: stirling)
    end
    Timecop.freeze(now - 190.minutes) do
      FactoryBot.create(:info_request, :embargoed, user: pro_user, title: 'Refugee housing provision 2020',
                                                   public_body: stirling)
    end
    Timecop.freeze(now - 130.minutes) do
      FactoryBot.create(:info_request, :embargoed, user: pro_user, title: 'Meeting details', public_body: defence)
    end
    Timecop.freeze(now - 70.minutes) do
      FactoryBot.create(:info_request, :embargoed, user: pro_user, title: 'Arrests and cautions 2020',
                                                   public_body: kent)
    end
    Timecop.freeze(now - 69.minutes) do
      FactoryBot.create(:info_request, :embargoed, user: pro_user, title: 'Bed provision', public_body: kingston)
    end

    using_pro_session(pro_user_session) do
      Timecop.freeze(now) do
        visit '/'
      end

      # The frontpage redirects Pro users to their dashboard. Wait for it, or the
      # screenshot catches the public frontpage.
      expect(page).to have_current_path(alaveteli_pro_dashboard_path)
      screenshot('screenshot-dashboard')

      # The user puts in another draft and another request
      Timecop.freeze(now - 68.minutes) do
        FactoryBot.create(:info_request, :embargoed, user: pro_user, title: 'Affordable housing policies',
                                                     public_body: southwark)
      end
      Timecop.freeze(now - 67.minutes) do
        FactoryBot.create(:draft_info_request, user: pro_user)
      end

      Timecop.freeze(now) do
        visit alaveteli_pro_info_requests_path
      end

      expect(page).to have_current_path(alaveteli_pro_info_requests_path)
      screenshot('screenshot-requests')
    end
  end

  it 'Pro Batch screenshot' do
    # Six of the councils are already in the batch, mixed in with the rest.
    councils = create_authorities(ProScreenshotSupport::SEARCHABLE_COUNCILS)
    draft = FactoryBot.create(:draft_info_request_batch, user: pro_user,
                                                         public_bodies: councils.values_at(0, 3, 6, 9, 12, 15))

    update_xapian_index

    using_pro_session(pro_user_session) do
      visit alaveteli_pro_batch_request_authority_searches_path(draft_id: draft)

      fill_in 'Search for an authority by name', with: 'council'
      # Wait for the results, which load after typing. Yarra isn't one of the
      # councils already in the batch, so it only shows once they have.
      expect(page).to have_content('Yarra City Council')

      screenshot('screenshot-batch-selection')
    end
  end

  it 'Pro All requests screenshot' do
    create_refugee_batch(pro_user)
    update_xapian_index

    using_pro_session(pro_user_session) do
      visit alaveteli_pro_info_requests_path(alaveteli_pro_request_filter: { search: 'refugee' })
      expect(page).to have_content('Searching for refugee')
      find('.batch-request label').click

      screenshot('screenshot-batch-list')
    end
  end
end
