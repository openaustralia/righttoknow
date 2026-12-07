# Disposable email checks send only the domain, and fail open

Right To Know asks UserCheck.com whether the domain of a sign-up address is
disposable, a relay, or unable to receive email (`lib/user_check.rb`, issue
#1049). Three decisions in it are easy to undo by accident.

**Only the domain leaves the server.** The request path is the domain, such as
`mailinator.com`. The part before the `@`, names, user ids and hashes of them
are never sent or logged, and log lines say what failed but not which domain.
Verdicts are cached per domain, so a domain we have already seen sends nothing
more. This is what keeps the disclosure to "someone signed up with an address
at this domain", which is what we weigh against APP 8 (cross-border
disclosure). Adding the address, even to improve accuracy, changes that, so it
needs a new decision.

**A lookup that fails scores nothing.** Timeouts, errors and an exhausted quota
return no verdict, so an outage leaves sign-up behaving as it did before the
checks existed. We chose that over failing closed, which would stop real people
signing up whenever a third party is down. The cost is that a site cannot tell
the checks have stopped except from the warning lines in the log. Failures are
cached for five minutes so an outage does not add three 5 second timeouts to
every sign-up.

**Scores come from `general.yml`, not `user_spam_scorer.yml`.** Two reasons.
The host's initializer sends every key in `user_spam_scorer.yml` to a setter on
`UserSpamScorer`, so a key it does not know about stops the app booting. And the
sign-up, sign-in and email-change checks pass their own `score_mappings` and a
threshold of 12, so a class-level `score_mappings` is not what runs there. The
registered score is also merged in after any configured one. Proposed upstream
in mysociety/alaveteli#9467; delete this when that lands.

Clean verdicts are cached for 2 days and flagged ones for 28. A clean verdict is
the risky one, because disposable providers register fresh domains that look
clean at first.

**The free plan's limits are enforced, not assumed.** The check also runs on
every sign-in, and the backfill needs more lookups than a month allows, so
`UserCheck::Budget` counts lookups over a rolling 31 days, keeps 300 back for
live traffic, and allows one a second. Over budget means no verdict, the same
as an outage. The counts live in the Rails cache, so a memcached restart resets
them, which the headroom under the limit absorbs. The one-a-second throttle has
the same cost: a sign-up that arrives within a second of another lookup is not
checked and is not cached, so it gets through. We accept that window rather than
make a person wait.

_Decided 2026-12-02._
