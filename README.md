# Right To Know

- [Right To Know](#right-to-know)
  - [Development](#development)
  - [Development environment](#development-environment)
    - [Option 1: Dev Container (recommended)](#option-1-dev-container-recommended)
    - [Option 2: Docker + Make](#option-2-docker--make)
    - [Option 3: Manual setup](#option-3-manual-setup)
  - [Seeding test data](#seeding-test-data)
  - [Pro subscriptions](#pro-subscriptions)
    - [Restricting a coupon to a billing interval](#restricting-a-coupon-to-a-billing-interval)
    - [Promotion codes](#promotion-codes)
  - [Contributing](#contributing)
  - [Deployment](#deployment)
    - [Prerequisites](#prerequisites)
    - [Deploy commands](#deploy-commands)
    - [First-time server setup](#first-time-server-setup)
  - [Authorities](#authorities)
    - [Adding new authorities](#adding-new-authorities)
      - [Should an agency be added?](#should-an-agency-be-added)
      - [Format of state name in authority names](#format-of-state-name-in-authority-names)
      - [Request email](#request-email)
      - [Public notes](#public-notes)
      - [Short name](#short-name)
      - [Removing an authority](#removing-an-authority)
    - [Jurisdictions](#jurisdictions)
    - [Categories](#categories)
      - [Federal](#federal)
      - [State and Territory](#state-and-territory)
      - [Local](#local)
    - [Adding more jurisdictions](#adding-more-jurisdictions)

[Right To Know](https://www.righttoknow.org.au/) lets you make and browse
Freedom of Information (FOI) requests in Australia. It is powered by the open
source FOI request platform [Alaveteli](http://www.alaveteli.org/).

This repository contains the theme package for Alaveteli for the Australian
deployment. If you find a problem with Right to Know, please report it to this
repository's
[issue tracker](https://github.com/openaustralia/righttoknow/issues).

## Development

At present, we [use a fork of Alaveteli](https://github.com/openaustralia/alaveteli) which contains minor changes to the core to support us. Our plan is to transition to using upstream as soon as possible.

To find out which version of Alaveteli a site is currently running, ask the site
rather than this README, which would only go stale:

- Production: <https://www.righttoknow.org.au/version.json>
- Staging: <https://www-staging.righttoknow.org.au/version.json>

If there is a fix or enhancement that is not specific to Right to Know/Australia changes should be submitted to the upstream [Alaveteli repository](https://github.com/mysociety/alaveteli) via a pull request. In the vast majority of cases we will not deploy a fix until it's been accepted upstream. This ensures we're all using the same code as much as possible.

There are two exceptions for now, which this theme carries until upstream releases them:

- Announcement styles and rich text, from [pull request 9644](https://github.com/mysociety/alaveteli/pull/9644). It adds two migrations, which run with the host's (`rake db:migrate` or `cap deploy:migrate`). See `lib/announcement_patches.rb` for what to delete when upstream releases it.
- Not offering internal review where it isn't available, from [pull request 9777](https://github.com/mysociety/alaveteli/pull/9777). See `lib/no_internal_review_patches.rb` for what to delete once Right To Know runs a release that includes it.

However if you'd like to adjust the look and feel of Right To Know, or to update copy like that found on the help pages, this is the place to make those changes.

## Development environment

This repository is an Alaveteli *theme* — it runs inside
[our fork of Alaveteli](https://github.com/openaustralia/alaveteli). You don't
need to check anything else out, though: the development environment below
clones Alaveteli for you (the `staging` branch by default) and wires this
theme into it, along with a working development configuration.

The stack matches Alaveteli's own Docker environment: Rails app, Sidekiq,
PostgreSQL, Redis, and [MailHog](https://github.com/mailhog/MailHog) to catch
outgoing email (at <http://localhost:1080>).

### Option 1: Dev Container (recommended)

Works with [VS Code](https://code.visualstudio.com/docs/devcontainers/containers)
(needs Docker installed) or [GitHub Codespaces](https://github.com/features/codespaces)
(needs nothing installed at all).

1. Open this repository in VS Code and choose **Reopen in Container** when
   prompted (or create a Codespace on GitHub).
2. Wait for setup to finish — the first run clones Alaveteli, installs gems,
   and migrates and seeds the databases, so it takes a while. The Rails
   server starts by itself once it's done.
3. Open <http://localhost:3000>. For the admin pages, open
   <http://localhost:3000/admin/requests?emergency=1> and enter the emergency
   admin's username and password from `config/general-righttoknow.yml.example`
   (`adminxxxx` / `passwordx`) in the browser's basic auth prompt, not the
   site's sign-in form. `make status` shows these addresses on the ports in
   use.

`config/general-righttoknow.yml.example` is only copied when
`alaveteli/config/general-righttoknow.yml` does not exist, so an existing
checkout keeps its old settings. Run `make clean` or `make clobber` to pick up
changes to the example. Both remove the `alaveteli` volume, so anything you
added to `alaveteli/config/general-righttoknow.yml` (such as Stripe test keys)
is lost and needs adding again.

**Pro pages without Stripe.** The example turns Pro on, as production does, but
has no Stripe keys. Signing in as `paul@localhost` shows the Pro dashboard and
header at `/pro/dashboard`. The pricing page (`/pro/pricing`), the plan page
(`/pro/plans`) and checkout call Stripe, so without your own Stripe test keys
(set in `alaveteli/config/general-righttoknow.yml`) they return an error.

Inside the container, Alaveteli lives at `/alaveteli` and this theme is
mounted at `/alaveteli-themes/righttoknow` (your workspace folder). Theme
changes take effect on reload; changes to Ruby files under `lib/` need a
server restart: `cd /alaveteli && bin/rails restart`, or use `make restart`
from the host.

### Option 2: Docker + Make

The same stack without VS Code — just Docker and `make`:

```bash
make up       # build, clone Alaveteli, migrate, seed, then start the site at http://localhost:3000
```

The first run takes a while; `make logs SERVICE=app` shows how it's going.

Other useful targets (`make help` lists them all):

```bash
make console  # Rails console
make restart  # restart the Rails server, after changing Ruby files under lib/
make test     # run this theme's specs (ARGS=spec/coupon_preview_spec.rb:42 to narrow)
make lint     # run RuboCop, as CI does
make seed     # load realistic AU test data (see "Seeding test data")
make shell    # shell in the app container
make status   # each container's health and host ports, then where to browse
make down     # stop, keeping the data
make clean    # also re-clone Alaveteli and rebuild, keeping the data
make reset    # remove this checkout's containers, images and data, then set up from scratch
```

To develop against a different Alaveteli branch or fork, set
`ALAVETELI_BRANCH` / `ALAVETELI_REPO` before the first `make up`, or run
`make clean` after changing them. If ports
3000 or 1080 are already in use on your machine, or you run more than one
worktree at once, see [Port clashes](AGENTS.md#port-clashes) in AGENTS.md.

### If the app won't start

Startup fails loudly on purpose, so a broken setup gets noticed instead of hiding behind a container that looks fine.
If setup fails, the `app` container stops. If the app isn't ready within `START_LIMIT` (20 minutes here, set in
`.devcontainer/compose.yaml`), it shows as unhealthy. Either way, `make up` reports the failure and the dev container
shows an error instead of opening.

To fix it:

1. `make status` shows which container stopped or is unhealthy, and `make logs SERVICE=app` shows why.
2. `make shell` opens a shell in a fresh `app` container even when it has stopped, so you can rerun the setup by hand
   and fix the problem.
3. `make up`, or reopen the dev container, to start again.

On a slow machine, a longer limit can go in `.env`, for example `START_LIMIT=40m`.

### Option 3: Manual setup

If you can't use containers, follow the
[Alaveteli manual installation docs](http://alaveteli.org/docs/installing/)
with our [Alaveteli fork](https://github.com/openaustralia/alaveteli), using
the layout Alaveteli's theme tooling expects:

1. Check out the fork, and create a sibling directory called
   `alaveteli-themes` with this repository inside it
   (`alaveteli/` and `alaveteli-themes/righttoknow/` side by side).
2. Copy this repository's `config/general-righttoknow.yml.example` to
   `alaveteli/config/general-righttoknow.yml`.
3. From the `alaveteli` directory run
   `bundle exec script/switch-theme.rb righttoknow`.

`make setup` installs the Ruby in `.ruby-version` with [mise](https://mise.jdx.dev) (preferred) or rbenv, then this
repository's own gems, which is enough to deploy and lint from the host.

## Seeding test data

[`script/seed_test_data.rb`](script/seed_test_data.rb) fills a development or
test environment with a realistic subset of production data so authority
listings, jurisdiction logic and request states behave like the real site.

It creates:

- A handful of **real authorities** per jurisdiction tag, taken from
  production's public `all-authorities.csv` export (public information only —
  name, tags, URL slug — no request PII). Every seeded authority is given a
  **dummy `@example.com` request email** so the environment can never contact a
  real authority.
- **Dummy requests** per authority spread across a range of statuses, with a
  subset of authorities carrying 3+ `requester_only` (prominence) requests.
- A **browse-by-category taxonomy** synthesised from the jurisdiction tags on
  the imported authorities. This is _not_ a copy of production's own category
  structure — production does not publish its category definitions.

The script refuses to run in `production`.

Run it against the Alaveteli **app** (not this theme repo) with `rails runner`.
In the development environment above it's one command:

```bash
make seed                        # or SEED_BODIES_PER_TAG=2, and the other variables below
```

or manually (from the `alaveteli` directory):

```bash
bundle exec rails runner \
  ../alaveteli-themes/righttoknow/script/seed_test_data.rb
```

Authorities and the browse-by-category page work immediately. Search and the
request listings are Xapian-backed and will **not** show seeded data until the
index is updated — `make seed` does this for you; otherwise either re-run with
`SEED_REBUILD_INDEX=1`, or run:

```bash
bundle exec rake xapian:destroy_and_rebuild_index \
  models="PublicBody User InfoRequestEvent"
```

Optional environment variables:

| Variable              | Purpose                                                                                                          |
| --------------------- | ---------------------------------------------------------------------------------------------------------------- |
| `SEED_CSV_URL`        | Override the production authorities CSV URL.                                                                     |
| `SEED_CSV_PATH`       | Read authorities from a local CSV instead of fetching (handy offline; expects the `all-authorities.csv` format). |
| `SEED_BODIES_PER_TAG` | Number of authorities per jurisdiction tag (default `5`).                                                        |
| `SEED_REBUILD_INDEX`  | Set to `1` to update the Xapian index at the end so seeded data shows up in search and request listings.         |

The script is idempotent: re-running it reuses existing authorities and
categories and won't stack additional seeded requests onto authorities that
already have them.

## Pro subscriptions

### Restricting a coupon to a billing interval

Stripe coupons can only be limited to a **product**, not to an individual
**price**. Because the Pro monthly and annual plans are two prices under one
product, Stripe's own `applies_to` restriction cannot stop a coupon from
discounting both. Some coupons are meant for a single plan (for example, a
monthly-only referral coupon).

The theme enforces a per-interval restriction itself, driven by coupon
**metadata** so the rule lives with the coupon in Stripe (no code change or
deploy needed to add or adjust restricted coupons):

- Add a metadata key `interval` to the coupon in the Stripe dashboard, set to
  the billing interval the coupon is allowed on: `day`, `week`, `month` or
  `year`. A monthly-only coupon takes `interval` = `month`.
- A coupon **without** an `interval` metadata key is unrestricted and applies to
  any plan, exactly as before.

With `interval` set, [`lib/controller_patches.rb`](lib/controller_patches.rb)
blocks the coupon at checkout on a non-matching plan (before any subscription is
created) and the live plan-page price preview refuses it too, so a discount is
never advertised that checkout would then reject.

For extra defence-in-depth you can also set the coupon's native `applies_to`
products to the Pro product; this stops it discounting any other product, though
it still can't separate monthly from annual.

### Promotion codes

The "Do you have a coupon code?" field on the plan page accepts a Stripe
**promotion code** as well as a coupon id. A promotion code is a customer-facing
string pointing at a coupon, and it carries restrictions a coupon cannot express:
a redemption cap for that code alone, first-time subscribers only, and an expiry
independent of the coupon's. Many codes can share one coupon, so a campaign can
be tracked and retired without touching the discount itself.

To add one, open the coupon in the Stripe dashboard and create a promotion code
against it.

Two things differ from coupons:

- **Promotion codes are not namespaced.** Coupon ids are prefixed with
  `STRIPE_NAMESPACE` (a typed `FOO` looks up the coupon `RTK-FOO`), but a
  promotion code is matched exactly as typed. Create the code as the string you
  want people to type.
- **Coupons win a collision.** A typed code is looked up as a coupon first, then
  as a promotion code, so a coupon `RTK-FOO` takes precedence over a promotion
  code `FOO`. Avoid using the same string for both.

Only **active** promotion codes resolve. Stripe deactivates a code when it
expires or hits its redemption cap, and a deactivated code reads as invalid
rather than expired.

Who enforces what:

| Restriction | Enforced by |
| --- | --- |
| `max_redemptions`, `expires_at`, per-customer | Stripe, on redemption |
| `first_time_transaction` | Stripe, plus a check here before any charge |
| `minimum_amount` | Stripe, plus a check here before any charge |
| `interval` metadata (see above) | This theme |

A `minimum_amount` is compared against the plan price **before tax and before
the discount**, so a $10 monthly plan meets a minimum of 1000 but not 1050. A
minimum set only in another currency is treated as unmeetable.

The `interval` and `humanized_terms` metadata keys are read from the underlying
coupon. You can override either on the promotion code's own metadata, so one
coupon can back several codes that describe themselves differently.

### Refreshing the Pro page screenshots

The four screenshots on [/pro](https://www.righttoknow.org.au/pro) are in
`app/assets/images/alaveteli-pro/` (`screenshot-dashboard.jpg`,
`screenshot-requests.jpg`, `screenshot-batch-selection.jpg` and
`screenshot-batch-list.jpg`), all 1280x966. Regenerate them after a visible
change to the header, navigation, footer or the Pro screens. They show a
fictional Pro account with fictional requests, and real public authority
names.

`spec/features/screenshots_feature.rb` makes them. It isn't named `_spec.rb`, so
a normal test run skips it, and it needs a few things the host Alaveteli app
doesn't have. None of these changes is committed, and in a Docker dev
environment they last only until the container is rebuilt:

1. Start the stack with `make up`, then open a shell with `make shell`.
2. In the host app (`/alaveteli`), add `gem 'selenium-webdriver'` and
   `gem 'timecop'` to the Gemfile's `:test` group and run `bundle install`.
   Selenium Manager downloads Chrome and chromedriver the first time it runs.
3. Chrome needs system libraries the image doesn't have. On Ubuntu:
   `apt-get install -y libatk1.0-0 libatk-bridge2.0-0 libxkbcommon0 libgbm1 libxcomposite1 libxdamage1 libxfixes3 libxrandr2 libatspi2.0-0 libasound2 libnss3 libcups2 libpango-1.0-0 libcairo2 fonts-liberation`.
4. In the host app's `config/general.yml`, make `SITE_NAME`, `PRO_SITE_NAME`
   (production's is `Right To Know Pro`) and `ENABLE_ALAVETELI_PRO` match
   production. The development file ends `PRO_SITE_NAME` with "(DEV)".
5. Run `make test ARGS=spec/features/screenshots_feature.rb`. It overwrites the
   four JPEGs.
6. Look at each image, and at `/pro` on a phone-width screen, then commit the
   JPEGs. Check that the `alt` text in
   `lib/views/alaveteli_pro/plans/index.html.erb` still describes them.

Times in the images are relative to when you run it, so they don't look dated.
It uses ImageMagick's `convert`, which the dev container already has.

## Contributing

If you want to modify the customised look and feel of Right To Know then you
should edit this repository however if it's something more general you probably
want to edit the upstream
[core Alaveteli software](https://github.com/mysociety/alaveteli/).

To contribute an enhancement or a fix to this theme:

- Fork the project on GitHub.
- Make a topic branch from the `staging` branch.
- Make your changes and test.
- Commit the changes without making changes to any files that aren't related to your enhancement or fix.
- Send a pull request against the `staging` branch.

## Deployment

The application is deployed using [Capistrano 3](https://capistranorb.com/). Deployment is run from this repository against the [alaveteli](https://github.com/openaustralia/alaveteli) codebase.

Releases to production happen as a staging→production release pull request.

### Prerequisites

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
- The server must have `shared/rbenv-version`, `shared/general.yml`, and all other shared files in place (managed by the [infrastructure repo](https://github.com/openaustralia/infrastructure))

To check which instances a stage will deploy to:

```bash
bundle exec cap staging aws:ec2:instances
```

### Deploy commands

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

### Account housekeeping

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
[ADR-0003](doc/adr/0003-dormant-account-deletion-is-three-ordered-passes.md).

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

### Disposable email domains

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
[ADR-0009](doc/adr/0009-disposable-email-checks-send-only-the-domain.md).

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

### Two factor authentication

`ENABLE_TWO_FACTOR_AUTH` gates the enrolment pages, backup codes, the profile links and the password-change challenge.
It does not gate sign in: anyone who has enrolled is challenged even if the flag is later turned off.
Staging and production set it in the infrastructure repository's `general.yml.j2`, not in this repository.
`config/general-righttoknow.yml.example` sets it to `true` for development.
That file is copied only when `alaveteli/config/general-righttoknow.yml` does not exist, so an existing checkout needs `ENABLE_TWO_FACTOR_AUTH: true` added by hand.

Anyone can enrol, and administrators are not required to.
There is no self-service recovery: a lost authenticator is reset by hand from the Rails console, following [the reset runbook](doc/two-factor-reset-runbook.md).
See [ADR 0010](doc/adr/0010-two-factor-recovery-is-a-manual-reset.md).
The help copy is at `/help/account_management`, shown (with its sidebar link and the privacy page's line about it) only while the flag is on.

### First-time server setup

After the [infrastructure repo](https://github.com/openaustralia/infrastructure) has provisioned the host, the shared path needs the config files in place before the first deploy. The deploy itself auto-creates any missing shared directories (cache, logs, storage, xapian indexes, vendored bundle, etc.) on each run via `deploy:check_shared`.

One-time bootstrap per server:

1. Ensure `<deploy_to>/shared/` exists (`ssh deploy@<host> 'mkdir -p <deploy_to>/shared'`).
2. Place the shared config files at the **top level of `shared/`** (basename only, not under `shared/config/`). The expected files — drawn from `SHARED_FILES` in `alaveteli/config/general-righttoknow.yml` — are:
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
See [ADR 0007](doc/adr/0007-alaveteli-0-47-0-0-is-a-one-way-upgrade.md).

`deploy:check_shared` runs at the start of every deploy and fails fast if any required file is missing.

### whatismyip trust-boundary check

`GET /whatismyip` reports the IP Rails sees for the request, to aid in checking cloudflare proxying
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

### MCP endpoint

`POST /mcp` is a [Model Context Protocol](https://modelcontextprotocol.io) endpoint, so that AI assistants
have one sanctioned, read-only way to look up public requests instead of loading the HTML pages.
It offers one tool, `get_request`, which returns what `/request/<url_title>.json` returns.
It checks every request as a visitor who isn't signed in, so hidden, requester-only and embargoed requests are never returned.
The code is in `lib/mcp_controller.rb`.

Off by default; set `PROVIDE_MCP: true` in `general.yml` to turn it on. It also needs the `mcp` gem
from `Gemfile.theme`, which deploys install. Each tool call writes a `[mcp]` line to the Rails log.

```bash
curl https://www-staging.righttoknow.org.au/mcp \
  -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
```

## Authorities

### Adding new authorities

#### Should an agency be added?

Not everything that the government considers to be a distinct agency is an
entity that people actually want to make requests to. It is very much a
subjective call, but always try and make the site most useful to the people who
use it. If there is a lot of unnecessary sub-division authorities for example,
requests will be more difficult to find in the site. Try to avoid this.
For example, the IT division or the head office of an agency are probably
just part of the agency itself for the purpose of information requests.

If a sub-department agency has a distinct office, it’s own website and
information request email address, and does stuff that people would want to make
requests about, it should probably be a distinct authority in Right To Know.

If in doubt, ask the team.

#### Format of state name in authority names

For state authorities often the name of the state appears in the name of the authority.

On the [_Art Gallery of NSW_ website](http://www.artgallery.nsw.gov.au/about-us/) they refer to their own name in three different forms: _Art Gallery NSW_, _Art Gallery of New South Wales_, and _Art Gallery of NSW_. We're currently using [_Art Gallery of NSW_](https://www.righttoknow.org.au/body/agnsw) because it is commonly used, succinct, and searchable. Therefore if the name of the state is in the name of the authority, use the form they use or the form in most common use.

When you need to choose, use real acronyms (NSW, ACT, WA, SA, NT) but not contractions (use Victoria, Tasmania, and Queensland, not VIC, TAS, or QLD).

#### Request email

When collecting the email address that requests to the authority are sent to, we need to find the
best address to deal with them directly. A specific address for the authority
isn’t always available, especially when they exist within a bigger department.
This is the order of preference for the authority’s request email:

1. Specific FOI address for sub-department agency (e.g.
   <foi@special_agency.gov.au>)
2. Specific address for sub-department agency at department (e.g.
   <special_agency@department.gov.au>)
3. Specific FOI address for department (e.g. <foi@department.gov.au>)
4. Generic address for department (e.g. <info@department.gov.au>)
5. Address for a specific person at the agency (e.g. <jane.zhang@dept.gov.au>)

A person’s address is the absolute last resort.

#### Public notes

You can add public notes about the authority. The notes are displayed on
the authority’s page, as an excerpt in lists of authorities, and as a highlighted
notice when someone makes a request to the authority. They are covered in the site search.

The note could include important information about requesting from this
department, key terms people might use when searching for the agency, and a
basic description of the authority. For example:

> HomeStart was created by the South Australian Government in 1989,
> as a response to high interest rates and a lack of affordable home loan
> finance options. HomeStart was established as a statutory corporation under
> the Housing and Urban Development (Administrative Arrangements) Act 1995 and
> reports to the Minister for Housing and Urban Development.

#### Short name

You can add abbreviated version of the authority’s name as it’s _short name_.
These are really useful because the common name for an agency might not be it’s
full formal name. For example, people commonly search “ABS” when looking for
the “Australian Bureau of Statistics”.

It’s very important to only add acronyms or abbreviations that people _really_ do use.
These are displayed on authority pages and lists of authorities, and having lots
of irrelevant short names adds unnecessary noise to the page.

#### Removing an authority

Authorities that are defunct aren’t actually removed from Right To Know.
Add the `defunct` tag to the authority and it will no longer be available for requests.
People can still find requests to the authority in search results and see all
the requests that were made to them while they were active.

### Jurisdictions

A unique aspect of Right To Know compared to other Alaveteli installations is
that we're in the process of supporting 9 different jurisdictions - Federal and
all the states and territories.

We have customisations in this theme to adjust the length of time authorities
have to respond to a request, the law names, and whether internal review is
offered, depending on what jurisdiction an authority is covered by. These
customisations rely on the use of Alaveteli's tags to work out what
jurisdiction an authority is covered by.

The table below show what tag you need to use for each jurisdiction. Don't
forget to also add the appropriate category tag, described in the section
below, for the authority you're adding.

| Jurisdiction | Tag       |
| ------------ | --------- |
| Federal      | `federal` |
| ACT          | `ACT`     |
| NSW          | `NSW`     |
| NT           | `NT`      |
| QLD          | `QLD`     |
| SA           | `SA`      |
| TAS          | `TAS`     |
| VIC          | `VIC`     |
| WA           | `WA`      |

Victoria and the ACT have no internal review, so Right To Know doesn't offer
one for their authorities. The `no_internal_review` tag does the same for any
other authority. Until Right To Know runs an Alaveteli release that includes
[mysociety/alaveteli pull request 9777](https://github.com/mysociety/alaveteli/pull/9777),
this theme carries a backport of it (see `lib/no_internal_review_patches.rb`).

### Categories

Public authority categories are configured in the Alaveteli admin interface.
This how we want Right To Know's categories organised:

#### Federal

| Title                                   | Description                                                   | Tag                                       |
| --------------------------------------- | ------------------------------------------------------------- | ----------------------------------------- |
| Agriculture                             | part of the Agriculture portfolio                             | `agriculture`                             |
| Attorney-General                        | part of the Attorney-General portfolio                        | `attorney_general`                        |
| Communications                          | part of the Communications portfolio                          | `communications`                          |
| Defence                                 | part of the Defence portfolio                                 | `defence`                                 |
| Education and Training                  | part of the Education and Training portfolio                  | `education_and_training`                  |
| Employment                              | part of the Employment portfolio                              | `employment`                              |
| Environment                             | part of the Environment portfolio                             | `environment`                             |
| Finance                                 | part of the Finance portfolio                                 | `finance`                                 |
| Foreign Affairs and Trade               | part of the Foreign Affairs and Trade portfolio               | `foreign_affairs_and_trade`               |
| Health                                  | part of the Health portfolio                                  | `health`                                  |
| Immigration & Border Protection         | part of the Immigration & Border Protection portfolio         | `immigration_and_border_protection`       |
| Industry and Science                    | part of the Industry and Science portfolio                    | `industry_and_science`                    |
| Infrastructure and Regional Development | part of the Infrastructure and Regional Development portfolio | `infrastructure_and_regional_development` |
| Prime Minister                          | part of the Prime Minister portfolio                          | `prime_minister`                          |
| Social Services                         | part of the Social Services portfolio                         | `social_services`                         |
| Treasury                                | part of the Treasury portfolio                                | `treasury`                                |
| Veterans' Affairs                       | part of the Veterans' Affairs portfolio                       | `veterans_affairs`                        |
| All Federal authorities                 | a Federal authority                                           | `federal`                                 |

#### State and Territory

| Title              | Description                    | Tag         |
| ------------------ | ------------------------------ | ----------- |
| ACT                | an ACT authority               | `ACT_state` |
| New South Wales    | a NSW authority                | `NSW_state` |
| Northern Territory | a Northern Territory authority | `NT_state`  |
| Queensland         | a Queensland authority         | `QLD_state` |
| South Australia    | a South Australian authority   | `SA_state`  |
| Tasmania           | a Tasmanian authority          | `TAS_state` |
| Victoria           | a Victorian authority          | `VIC_state` |
| Western Australia  | a Western Australian authority | `WA_state`  |

#### Local

| Title              | Description                  | Tag           |
| ------------------ | ---------------------------- | ------------- |
| New South Wales    | a NSW Council                | `NSW_council` |
| Northern Territory | a Northern Territory Council | `NT_council`  |
| Queensland         | a Queensland Council         | `QLD_council` |
| South Australia    | a South Australian Council   | `SA_council`  |
| Tasmania           | a Tasmanian Council          | `TAS_council` |
| Victoria           | a Victorian Council          | `VIC_council` |
| Western Australia  | a Western Australian Council | `WA_council`  |

### Adding more jurisdictions

When adding authorities for jurisdictions we don't yet cover we need to:

- Update help and other text:
  - [https://www.righttoknow.org.au/help/unhappy#complaining](https://github.com/openaustralia/righttoknow/blob/338b2d26891b81f326fb5e4dda9a26861f01d2d5/lib/views/help/unhappy.html.erb#L58-L67)
  - [https://www.righttoknow.org.au/help/requesting#missing_body](https://github.com/openaustralia/righttoknow/blob/338b2d26891b81f326fb5e4dda9a26861f01d2d5/lib/views/help/requesting.html.erb#L59-L70)
  - [https://www.righttoknow.org.au/help/requesting#ico_help](https://github.com/openaustralia/righttoknow/blob/338b2d26891b81f326fb5e4dda9a26861f01d2d5/lib/views/help/requesting.html.erb#L265-L287)
  - [https://www.righttoknow.org.au/body/list/all](https://github.com/openaustralia/righttoknow/blob/338b2d26891b81f326fb5e4dda9a26861f01d2d5/lib/views/public_body/_list_sidebar_extra.html.erb#L1-L3)
- Check whether the jurisdiction has internal review, and if not, add it to
  `PublicBody#no_internal_review?` in `lib/model_patches.rb`
- Upload the new authorities (with the correct tags, see above)
- Add categories (see above)

This project is tested with [BrowserStack](https://email.browserstack.com/c/eJwkyDtywyAQANDTmA4GMN-Cs2RW7K7NyBIRSFGOnyLtw-IXj1FQMTHoYKwNSbyLjcnTM9pcvdOBjKWYELJlHWMmH0UrIbGuDPDMkeHLVPZGa2dtMM44NRvS2g7Jg46L9lMyyu-O1ySYp5EbtN3L1yDaZfIZcwjOL3Ku-Hs8nKYN2kfxoPlGmquqfROfct-3Wka_J415Qv3nURbaH053YNXHS8Elfor9CwAA__9z00N9)
