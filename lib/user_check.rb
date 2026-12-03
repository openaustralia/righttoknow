# frozen_string_literal: true

require 'net/http'
require 'json'
require File.expand_path('user_check_budget.rb', __dir__)

##
# Disposable and relay email domain detection for the host's UserSpamScorer
# (openaustralia/righttoknow#1049), using the UserCheck.com domain API.
# Modelled on WhatDoTheyKnow's integration in mysociety/whatdotheyknow-theme.
# A core version is proposed in mysociety/alaveteli#9467; delete this file once
# that lands.
#
# The off switch is the key: with no USERCHECK_API_KEY in general.yml nothing
# is registered and nothing is sent. See "Disposable email domains" in
# README.md and doc/adr/0008-disposable-email-checks-send-only-the-domain.md.
#
# PRIVACY CONTRACT (APP 8, cross-border disclosure): the only thing that ever
# leaves this server is the domain of an email address, such as
# `mailinator.com`, never the local part, never a name, and never an IP
# address from our side. Results are cached per domain, so a domain we have
# already seen sends nothing more. Keep it that way: do not add the address, a
# user id or a hash of either to the request or to a log line.
module UserCheck
  API_BASE_URL = 'https://api.usercheck.com'
  REQUEST_TIMEOUT = 5 # seconds, for both opening the connection and reading

  # A domain flagged as disposable or relay almost never becomes legitimate, so
  # that verdict can live for a long time. A clean verdict is the risky one:
  # disposable providers register fresh domains that look clean for their first
  # days, so it expires quickly. Failures are cached briefly so an outage or an
  # exhausted quota does not turn every sign-up into three 5 second timeouts.
  FLAGGED_CACHE_DURATION = 28.days
  CLEAN_CACHE_DURATION = 2.days
  FAILURE_CACHE_DURATION = 5.minutes

  # WhatDoTheyKnow's weights. The host's sign-up, sign-in and email-change
  # checks block above a score of 12, so a disposable domain alone blocks, a
  # relay domain alone does not, and a relay domain with an invalid MX record
  # (15) does. Override per site with the USERCHECK_*_SCORE keys in general.yml.
  DEFAULT_SCORES = { disposable: 20, relay: 10, invalid_mx: 5 }.freeze

  # Letters, digits and hyphens in dot separated labels. Anything else,
  # including internationalised domains, is not looked up and so scores nothing.
  DOMAIN_FORMAT = /\A(?=.{1,253}\z)[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?
                   (?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+\z/x

  SCORING_METHODS = {
    email_domain_is_disposable: [:disposable, ->(result) { result[:disposable] }],
    email_domain_is_relay: [:relay, ->(result) { result[:relay] }],
    email_domain_invalid_mx: [:invalid_mx, ->(result) { result[:mx_valid] == false }]
  }.freeze

  class << self
    # `get` treats a nil default as "no default" and raises when the key is
    # missing from general.yml, so absent settings default to an empty string.
    def api_key
      AlaveteliConfiguration.get('USERCHECK_API_KEY', '').presence
    end

    def enabled?
      api_key.present?
    end

    # The score for one check: the site's USERCHECK_<NAME>_SCORE, or the default.
    def score(check)
      configured = AlaveteliConfiguration.get("USERCHECK_#{check.to_s.upcase}_SCORE", '')
      Integer(configured, exception: false) || DEFAULT_SCORES.fetch(check)
    end

    # Returns `{ disposable:, relay:, mx_valid: }` for the domain, or nil when
    # it could not be checked (disabled, malformed, over budget, throttled, or
    # the lookup failed). Nil must always be treated as "no signal", so an
    # outage or an exhausted quota degrades to the behaviour we had before this
    # existed. Answers from the cache cost nothing.
    #
    # `backfill: true` is for DisposableAccounts, which paces itself: no
    # throttle, the live traffic reserve is left alone, and a clean verdict is
    # kept for as long as a flagged one so a run that stops at the budget
    # resumes where it left off instead of starting again.
    def lookup(domain, backfill: false)
      return unless enabled?

      domain = domain.to_s.strip.downcase
      return unless DOMAIN_FORMAT.match?(domain)

      cache_key = "usercheck:domain:#{domain}"
      cached = Rails.cache.read(cache_key)
      return cached || nil unless cached.nil? # `false` is a cached failure

      return unless Budget.claim(backfill: backfill)

      result = request(domain)
      Rails.cache.write(cache_key, result || false, expires_in: cache_duration(result, backfill))
      result
    end

    def register_scoring_methods
      SCORING_METHODS.each do |name, (check, flagged)|
        UserSpamScorer.register_custom_scoring_method(
          name,
          score(check),
          proc do |user|
            result = lookup(user.email_domain)
            result.present? && flagged.call(result)
          end
        )
      end
    end

    private

    def cache_duration(result, backfill)
      return FAILURE_CACHE_DURATION unless result
      return FLAGGED_CACHE_DURATION if backfill || result[:disposable] || result[:relay]

      CLEAN_CACHE_DURATION
    end

    # Log lines say what went wrong but never which domain was being checked.
    def request(domain)
      uri = URI("#{API_BASE_URL}/domain/#{domain}")
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.open_timeout = REQUEST_TIMEOUT
      http.read_timeout = REQUEST_TIMEOUT

      get = Net::HTTP::Get.new(uri)
      get['Authorization'] = "Bearer #{api_key}"
      response = http.request(get)

      unless response.code == '200'
        Rails.logger.warn("UserCheck: lookup failed with HTTP #{response.code}")
        return
      end

      data = JSON.parse(response.body)
      { disposable: data['disposable'] == true,
        relay: data['relay_domain'] == true,
        mx_valid: data['mx'] }
    rescue StandardError => e
      # Timeouts, DNS and TLS failures and bad JSON all mean the same thing
      # here: carry on without a verdict rather than block a sign-up.
      Rails.logger.warn("UserCheck: lookup failed (#{e.class})")
      nil
    end
  end
end

Rails.application.config.after_initialize do
  UserCheck.register_scoring_methods if UserCheck.enabled?
end
