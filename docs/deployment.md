# Deployment

The application is deployed using [Capistrano 3](https://capistranorb.com/). Deployment is run from this repository against the [alaveteli](https://github.com/openaustralia/alaveteli) codebase.

Releases to production happen as a staging to production release pull request.

## Prerequisites

Capistrano looks up the EC2 deploy targets dynamically by their `Application` and `Stage` tags
and tunnels SSH through [AWS SSM Session Manager](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager.html)
rather than connecting to a public hostname, so you need:

- The [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)
  and the [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html)
  installed
- An AWS profile named `oaf` with permission to describe EC2 instances and start SSM sessions.
  `config/deploy.rb` sets `AWS_PROFILE` to `oaf` unless you have already set it, so instance
  lookup and the SSM tunnel always use the same account; set `AWS_PROFILE` yourself if your
  profile is named something else
- An SSH key for the `deploy` user (SSH still runs as normal inside the SSM tunnel). If your
  key isn't picked up by default, add a `Host i-*` entry with `IdentityFile` to `~/.ssh/config`
- Gems installed: `bundle install --with deployment`
- The server must have `shared/rbenv-version`, `shared/general.yml`, and all other shared files in place (managed by the [infrastructure repo](https://gitlab.com/openaustralia/infrastructure))

To check which instances a stage will deploy to:

```bash
bundle exec cap staging aws:ec2:instances
```

## Deploy commands

Deploy to staging:

```bash
bundle exec cap staging deploy
```

Deploy to production:

```bash
bundle exec cap production deploy
```

Run database migrations only (maintenance page shown automatically):

```bash
bundle exec cap staging deploy:migrate
bundle exec cap production deploy:migrate
```

Restart the application without deploying:

```bash
bundle exec cap staging deploy:restart
bundle exec cap production deploy:restart
```

Rebuild the Xapian search index:

```bash
bundle exec cap staging xapian:destroy_and_rebuild_index
bundle exec cap production xapian:destroy_and_rebuild_index
```

## Account housekeeping

One-off jobs that act on people's accounts. Each is **dry unless you pass `DRYRUN=0`**, and each
prints account ids and dates rather than email addresses, so the output is safe to paste into an
issue as a record of what ran.

Destroy never-confirmed accounts that have no content and are over two years old
([#1096](https://github.com/openaustralia/righttoknow/issues/1096)):

```bash
# List what would go, and check the count against production before acting
bundle exec cap production accounts:destroy_never_confirmed

# Start small, check Sentry, then run the rest
bundle exec cap production accounts:destroy_never_confirmed DRYRUN=0 LIMIT=10
bundle exec cap production accounts:destroy_never_confirmed DRYRUN=0
```

These accounts never confirmed their email address, so they cannot be warned first and are handled
separately from the dormant-account notice. What "never-confirmed" and "dormant" mean, and why the
order matters, is in `AGENTS.md` under "Key domain knowledge" and in
[ADR-0003](../doc/adr/0003-dormant-account-deletion-is-three-ordered-passes.md).

Tell the remaining dormant accounts they will be removed unless they sign in
([#1095](https://github.com/openaustralia/righttoknow/issues/1095)):

```bash
# List who would be notified, and the removal date the email would quote
bundle exec cap production accounts:send_dormant_notices

# Send one tranche, then watch the bounce count before sending the next
bundle exec cap production accounts:send_dormant_notices DRYRUN=0 LIMIT=20
bundle exec cap production accounts:send_dormant_notices DRYRUN=0
```

**Do not send these live until bounce recording works
([#1094](https://github.com/openaustralia/righttoknow/issues/1094)).** Without it nothing suppresses
repeat sends to addresses that have permanently failed, and there is no way to judge the send. Right
to Know's sending reputation is what gets FOI requests delivered to authorities.

Each notice quotes a removal date of the run date plus 60 days, and each account notified is tagged
`dormant_account_notice:<date>` so a later run never mails the same person twice. **The host's
`users:destroy_unused` cron must not be enabled before the latest date any tranche was told.** The
run prints that date so it can be recorded on the issue.

Either job can be run from a shell on the server, with the same environment variables:

```bash
cd /srv/www/production/current
lib/themes/righttoknow/script/destroy-never-confirmed-accounts
lib/themes/righttoknow/script/send-dormant-account-notices
```

## Disposable email domains

Sign-ups from throwaway email addresses are a main source of spam accounts
([#1049](https://github.com/openaustralia/righttoknow/issues/1049), following on from #826). When
`USERCHECK_API_KEY` is set in `general.yml`, three checks are added to the host's `UserSpamScorer`
using the [UserCheck.com](https://www.usercheck.com/) domain API (`lib/user_check.rb`). With no key
nothing is registered and nothing is sent.

| Check | What UserCheck reports | Default score | Setting in `general.yml` |
| --- | --- | --- | --- |
| `email_domain_is_disposable` | a temporary or disposable provider | 20 | `USERCHECK_DISPOSABLE_SCORE` |
| `email_domain_is_relay` | a forwarding service such as SimpleLogin or Hide My Email | 10 | `USERCHECK_RELAY_SCORE` |
| `email_domain_invalid_mx` | the domain is not set up to receive email | 5 | `USERCHECK_INVALID_MX_SCORE` |

The host blocks sign-up, sign-in and email change when the total is **above 12** (see
`app/controllers/concerns/user_spam_check.rb` in the host, which is why the host's own `score_mappings`
setting has no effect on these). So a disposable domain blocks on its own, a relay domain or an invalid
MX does not, and a relay domain with an invalid MX does. Because sign-in is checked too, **someone who
already has an account at a disposable domain is blocked at their next sign-in** once the key is set. Run
the tagging job below first to see how many accounts that is.

Where this runs: `ENABLE_ANTI_SPAM` (or `BLOCK_SPAM_SIGNUPS` / `BLOCK_SPAM_SIGNINS`) must be true for
the host to block rather than only notify. Production sets `ENABLE_ANTI_SPAM: true`.

**What is sent.** Only the domain of an address, for example `mailinator.com`. Never the part before the
`@`, a name, or anything from our side that identifies a person. Verdicts are cached per domain (28 days
when flagged, 2 days when clean, 5 minutes after a failure), so a domain we have already seen sends
nothing more. A lookup that fails, times out or hits the quota scores nothing, so an outage leaves us
where we were before the checks existed. UserCheck's own documentation says requests are logged with
IP addresses for 90 days and that data can leave the EU under standard contractual clauses; its pages
disagree about where the API is hosted. Check that and APP 8 before setting the key in production. See
[ADR-0009](../doc/adr/0009-disposable-email-checks-send-only-the-domain.md).

**Staying inside the free plan.** UserCheck's documentation (read 2 December 2026, check again before
relying on it) lists a free plan of 1,000 lookups a month at one a second. `lib/user_check_budget.rb`
enforces that rather than hoping:

- Lookups are counted over a rolling 31 days, which is never shorter than a billing cycle. Past
  `USERCHECK_MONTHLY_LIMIT` (default 900, leaving headroom) no new domain is looked up and nothing is
  scored until lookups age out of the window. A warning is logged once a day while that holds.
- No more than one lookup a second across all web processes. A lookup that loses the race scores nothing
  and is tried again next time.
- Answers from the cache cost nothing, so only a domain not seen recently uses a lookup.
- The counts live in the Rails cache (memcached in production). If memcached restarts the count starts
  again from zero, which is what the 100 lookup headroom is for.

Measured on production on 2 December 2026, counts only: 1,694 distinct email domains across 10,318
accounts, 301 of them among accounts less than two years old; 342 sign-ins in the last 30 days across 49
domains; and only a handful of new domains a month. Sign-ins matter because the host checks them too. So
steady use is a few hundred lookups a month at most, and **the one-off backfill is the only thing that
does not fit**: it would need about 1,700 lookups. It therefore works newest accounts first, never uses
the 300 lookups kept back for sign-ups and sign-ins, and stops when the rest is spent. Its verdicts are
remembered for 28 days, so running it again carries on where it stopped; on the free plan it would take a few runs spread over
several months. If the plan changes, set `USERCHECK_MONTHLY_LIMIT` to its credits less a
margin.

**A temporary paid plan** is how the first backfill will run, instead of spreading it over months. Run it with all three scores set to `0` first, so the host's sign-in check blocks nobody before
you have seen who is tagged. Afterwards remove `USERCHECK_MONTHLY_LIMIT`, run
`bundle exec rails runner 'UserCheck::Budget.reset!'` on the server, then downgrade. Without the reset the
window still holds the backfill's lookups, and live checks pause for up to 31 days. The step by step
version is in the infrastructure issue (GitLab #919) and the pull request for #1049.

Tag accounts that already use a disposable domain (dry unless `DRYRUN=0`, prints ids, dates and the
domain but never addresses):

```bash
# See what would be tagged. This does look each domain up, so it spends lookup budget
bundle exec cap production accounts:tag_disposable_emails

# Look up only the first 50 domains (newest accounts first), then tag
bundle exec cap production accounts:tag_disposable_emails DRYRUN=0 LIMIT=50
bundle exec cap production accounts:tag_disposable_emails DRYRUN=0
```

It tags accounts `disposable_email` and does nothing else: no suspension and no lower content limit.
It gives up after five lookups in a row fail, rather than spend the budget against a dead API.

Locally, set `USERCHECK_API_KEY` in `config/general.yml` of the host app to try it. The specs
(`spec/user_check*_spec.rb`, `spec/disposable_accounts_spec.rb`) fake the
API and need no key.

## Two factor authentication

`ENABLE_TWO_FACTOR_AUTH` gates the enrolment pages, backup codes, the profile links and the password-change challenge.
It does not gate sign in: anyone who has enrolled is challenged even if the flag is later turned off.
Staging and production set it in the infrastructure repository's `general.yml.j2`, not in this repository.
`config/general-righttoknow.yml.example` sets it to `true` for development.
That file is copied only when `alaveteli/config/general-righttoknow.yml` does not exist, so an existing checkout needs `ENABLE_TWO_FACTOR_AUTH: true` added by hand.

Anyone can enrol, and administrators are not required to.
There is no self-service recovery: a lost authenticator is reset by hand from the Rails console, following [the reset runbook](../doc/two-factor-reset-runbook.md).
See [ADR 0010](../doc/adr/0010-two-factor-recovery-is-a-manual-reset.md).
The help copy is at `/help/account_management`, shown (with its sidebar link and the privacy page's line about it) only while the flag is on.

## First-time server setup

After the [infrastructure repo](https://gitlab.com/openaustralia/infrastructure) has provisioned the host, the shared path needs the config files in place before the first deploy. The deploy itself auto-creates any missing shared directories (cache, logs, storage, xapian indexes, vendored bundle, etc.) on each run via `deploy:check_shared`.

One-time bootstrap per server:

1. Ensure `<deploy_to>/shared/` exists (`ssh deploy@<host> 'mkdir -p <deploy_to>/shared'`).
2. Place the shared config files at the **top level of `shared/`** (basename only, not under `shared/config/`). The expected files - drawn from `SHARED_FILES` in `alaveteli/config/general-righttoknow.yml` - are:
   - `general.yml`
   - `database.yml`
   - `sidekiq.yml`
   - `storage.yml`
   - `user_spam_scorer.yml`
   - `rails_env.rb`
   - `newrelic.yml`
   - `master.key` (Alaveteli 0.47.0.0 and later, see below)
   - `credentials.yml.enc` (Alaveteli 0.47.0.0 and later, see below)
   - `foi-live-creation.png`
   - `foi-user-use.png`
   - `rbenv-version`
3. Run the first deploy: `bundle exec cap <stage> deploy`.

`master.key` and `credentials.yml.enc` hold the Active Record Encryption keys that Alaveteli 0.47.0.0 uses for sensitive database columns, such as two factor authentication secrets.
The infrastructure repository's `righttoknow` role writes them from Ansible vault, with a separate pair for each stage, and the role refuses to run until they exist.
Do not generate them on the server and never regenerate them: without the key those columns cannot be read, and rolling back to 0.46.8.0 is unsupported once the secrets are encrypted.
See [ADR 0007](../doc/adr/0007-alaveteli-0-47-0-0-is-a-one-way-upgrade.md).

`deploy:check_shared` runs at the start of every deploy and fails fast if any required file is missing.

## whatismyip trust-boundary check

`GET /whatismyip` reports the IP Rails sees for the request, to aid in checking Cloudflare proxying
with a one-line curl rather than a real sign-in or a log dig. It returns the IP, or the IP plus
` FAIL` if that IP falls within Cloudflare's own published ranges - a sign the trust boundary isn't rewriting
it to the real visitor IP. If Cloudflare's published ranges can't be fetched or look truncated, it
returns the IP plus ` UNABLE TO CHECK` rather than guessing.

It should report the same value as https://whatismyip.akamai.com/

Off by default; set `PROVIDE_WHATISMYIP: true` in `general.yml` to turn it on.

```bash
curl https://www.righttoknow.org.au/whatismyip
curl https://www-staging.righttoknow.org.au/whatismyip
```
