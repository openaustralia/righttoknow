# frozen_string_literal: true

module UserCheck
  ##
  # Keeps UserCheck lookups inside the free plan: 1,000 lookups a month at one
  # a second (UserCheck's docs, read 2 December 2026). See "Disposable email
  # domains" in README.md.
  #
  # Lookups are counted over a rolling 31 days, never shorter than a billing
  # cycle whatever day it starts, and stop short of the limit. The headroom
  # covers a count lost when memcached restarts, and anyone testing the key by
  # hand. Set USERCHECK_MONTHLY_LIMIT in general.yml to the plan's credits less
  # a margin if the plan changes.
  module Budget
    WINDOW_DAYS = 31
    DEFAULT_LIMIT = 900

    # The backfill (DisposableAccounts) may not dip into this much of the
    # budget, which is kept for sign-ups and sign-ins. In production's last 30
    # days those needed well under 350 lookups (342 sign-ins, 49 distinct
    # domains).
    LIVE_TRAFFIC_RESERVE = 300

    # One lookup a second across every web process. A lookup that loses the
    # race scores nothing and is not cached, so the next attempt tries again.
    MIN_SECONDS_BETWEEN_LOOKUPS = 1

    class << self
      def limit
        configured = AlaveteliConfiguration.get('USERCHECK_MONTHLY_LIMIT', '')
        Integer(configured, exception: false) || DEFAULT_LIMIT
      end

      def used
        keys.sum { |key| Rails.cache.read(key).to_i }
      end

      # Lookups still allowed in the rolling window, before the limit.
      def remaining
        [limit - used, 0].max
      end

      # Forgets every counted lookup. For when the plan changes: after a paid
      # month's backfill the window still holds thousands of lookups, which
      # would stop live checks for up to 31 days once the limit goes back down.
      def reset!
        keys.each { |key| Rails.cache.delete(key) }
      end

      # Counts a lookup, and returns true, if one may go ahead now. Counted
      # before the request, since a failure may still use quota. Plain read and
      # write rather than an atomic increment so that it behaves the same on
      # every cache store; at one lookup a second a lost count is covered by the
      # headroom. A backfill paces itself, so skips the rate limit but leaves
      # the live traffic reserve alone.
      def claim(backfill:)
        return false unless within_budget?(backfill ? LIVE_TRAFFIC_RESERVE : 0)
        return false unless backfill || not_throttled?

        key = key_for(Time.current.utc.to_date)
        Rails.cache.write(key, Rails.cache.read(key).to_i + 1, expires_in: (WINDOW_DAYS + 1).days)
        true
      end

      private

      def within_budget?(reserve)
        return true if remaining > reserve

        warn_once if remaining <= 0
        false
      end

      def not_throttled?
        Rails.cache.write('usercheck:throttle', true, unless_exist: true,
                                                      expires_in: MIN_SECONDS_BETWEEN_LOOKUPS.seconds)
      end

      def key_for(date)
        "usercheck:lookups:#{date.iso8601}"
      end

      def keys
        today = Time.current.utc.to_date
        (0...WINDOW_DAYS).map { |ago| key_for(today - ago) }
      end

      # Once a day, so a site can tell the checks have stopped without the log
      # filling up.
      def warn_once
        return unless Rails.cache.write('usercheck:budget_warned', true, unless_exist: true, expires_in: 1.day)

        Rails.logger.warn("UserCheck: #{limit} lookups used in the last #{WINDOW_DAYS} days, " \
                          'so no new domains are being checked until some fall out of that window')
      end
    end
  end
end
