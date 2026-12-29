# AGENTS.md

This file provides guidance to AI coding agents (Claude Code, GitHub Copilot, and others) when working with code
in this repository. `CLAUDE.md` and `.github/copilot-instructions.md` point here so the guidance lives in one
place.

## What this repository is

This is **not** a standalone Rails app. It is the *theme package* for
[Right To Know](https://www.righttoknow.org.au/), the Australian deployment of
the open source FOI platform [Alaveteli](http://www.alaveteli.org/). Right To
Know runs on a [fork of Alaveteli](https://github.com/openaustralia/alaveteli)
with this theme checked out inside it at `lib/themes/righttoknow`. Everything
here — patches, views, assets, translations — is loaded into and overlaid onto
that host Alaveteli app at boot; none of it runs on its own.

Split of responsibility: if a change is Right To Know/Australia-specific (look
and feel, help page copy, AU jurisdiction rules, Pro pricing behaviour for this
site), it belongs here. If it's a general Alaveteli fix or feature, it should
go to the upstream [mysociety/alaveteli](https://github.com/mysociety/alaveteli)
repo instead — this fork won't deploy an unaccepted upstream change.

Three deliberate, temporary exceptions are backported here from unmerged
upstream pull requests:
- announcement styles and rich text, from
  [pull request 9644](https://github.com/mysociety/alaveteli/pull/9644). It
  includes migrations, which the theme registers itself.
  `lib/announcement_patches.rb` lists everything to delete once upstream
  releases it;
- not offering internal review where it isn't available, from
  [pull request 9777](https://github.com/mysociety/alaveteli/pull/9777).
  `lib/no_internal_review_patches.rb` lists everything to delete once Right To
  Know runs a release that includes it, and a spec fails as a reminder.
- JSON for a single message of a request, from
  [pull request 9873](https://github.com/mysociety/alaveteli/pull/9873).
  `lib/message_json_patches.rb` lists everything to delete once Right To Know
  runs a release that includes it, and a spec fails as a reminder.

Don't backport any other upstream change unless a maintainer asks for it, and
then follow the same pattern.

Small, low-capacity charity team (OpenAustralia Foundation) — favour simple,
low-maintenance solutions over ones that need ongoing attention.

This repo is worked on via terminal Claude Code and other editors alike — keep
guidance and commands in this file tool-agnostic (plain shell commands, not
editor-specific steps), both when following it and when adding to it.

## Docker development environment

One stack, defined in `.devcontainer/compose.yaml`, serves every way of working: `make`, plain `docker compose`
(through the root `compose.yaml`), and the dev container in VS Code, RubyMine, Codespaces or
`devcontainer up --workspace-folder .`. They all share the same containers and data.

```
make up           # everything, including the app at http://localhost:3000, once it's ready
make services-up  # PostgreSQL, Redis and MailHog only
make status       # each container's health and host ports, then where to browse
make logs         # follow the logs (SERVICE=<name> for one container)
make shell        # a shell in the app container, or a fresh one if it has stopped
make test         # this theme's specs (ARGS=spec/coupon_preview_spec.rb:42 to narrow)
make lint         # RuboCop, as CI runs it
make console      # a Rails console
make restart      # restart the Rails server, after changing Ruby files under lib/
make seed         # realistic AU authorities and requests (SEED_BODIES_PER_TAG=2 for fewer)
make down         # stop and remove the containers, keeping the data
make clean        # also remove built images and dependencies, so the next start rebuilds; keeps the data
make clobber      # also remove the data, and prune unused Docker images and cache machine-wide
```

`make up` and `make services-up` return once every service passes its healthcheck. Run `make` for the full list.
A start that takes longer than `START_LIMIT` (in `.devcontainer/compose.yaml`) counts as failed, and stops loudly on purpose;
see "If the app won't start" in the README.

The app container runs `.devcontainer/setup.sh` and then the Rails server every time it starts. On the first run that
clones Alaveteli into a volume, installs gems and loads sample data, so it takes a while. Restart the server with
`make restart`, which is needed after changing Ruby files under `lib/`.

### Port clashes

| Variable       | Default | Publishes          |
|----------------|---------|--------------------|
| `RAILS_PORT`   | 3000    | the Rails server   |
| `MAILHOG_PORT` | 1080    | the MailHog web UI |
| `BIND_ADDRESS` | 127.0.0.1 | the site and MailHog; set to `0.0.0.0` for others with access to this network |

Put overrides in `.env` at the repo root, which is gitignored, with different values in each worktree. Compose reads
it however you start the stack. Containers and data are named `righttoknow` (`name:` in `compose.yaml`), so a second checkout of
this repo, such as a worktree, shares them unless its `.env` also sets its own `COMPOSE_PROJECT_NAME`. For
host-side commands to see the same values, put `dotenv` in a gitignored `.envrc` if you use direnv, or
run `set -a; . ./.env; set +a`. Services you rarely need from the host get a random port, which `make status` shows.
To see what holds a port, use `ss -ltnp | grep 3000` (Linux) or `lsof -iTCP:3000 -sTCP:LISTEN` (macOS); another
project's stack is the usual culprit.

## Tests and linting

Specs live in `spec/` but are **RSpec specs for the host Alaveteli app**, not
a self-contained suite — each one's first real line loads the host's
`spec/spec_helper` via a relative path (`../../../../spec/spec_helper`), which
only resolves when this repo is checked out at `alaveteli/lib/themes/righttoknow`.
They also set `ALAVETELI_TEST_THEME = 'righttoknow'` so the host's
`config/initializers/theme_loader` loads this theme during the run.

`make test` runs them in the app container, preparing the test database first, and `ARGS=` takes paths relative
to this repo. Without Docker, `cd` into the host Alaveteli checkout and run rspec from there, pointing at this
theme's spec files, e.g.:

```bash
cd ../alaveteli   # the host app, with this theme at lib/themes/righttoknow
bundle exec rspec lib/themes/righttoknow/spec/coupon_price_restriction_spec.rb
```

There is also a `test/` directory (Minitest/`ActiveSupport::TestCase`) but it
only contains the generated placeholder test — it is not actively used.

CI (`.github/workflows/rubocop.yml`) only runs Rubocop, not the spec suite.
`make lint` runs the same RuboCop version as CI, in the app container. On the host, after `make setup` (which
installs the Ruby in `.ruby-version` with mise or rbenv, then this repo's gems):

```bash
bundle exec rubocop
```

`.rubocop_todo.yml` holds a shrinking baseline of pre-existing offences; new
code should not add to it, and it's worth clearing entries you touch anyway.

## Architecture

### Theme loading (`lib/alavetelitheme.rb`)

The entry point the host app requires. It:

- Prepends this theme's `lib/views` to every controller's and mailer's view
  path (`prepend_view_path`), so an ERB file here overrides the host's view of
  the same name at the same relative path.
- Prepends this theme's `app/assets/{stylesheets,images,javascripts,fonts}` to
  the asset pipeline paths, so theme assets shadow host assets of the same name.
- Requires the nine patch files below so their monkey-patches load at boot.
- Registers `lib/config/custom-routes.rb` with the host's
  `$alaveteli_route_extensions` so its routes get drawn.
- Wires FastGettext to check `locale-theme/en` for translations before falling
  back to the host's own `locale/`.

### Monkey-patch files (`lib/*_patches.rb`)

Most patch host Alaveteli classes with `class_eval` or `prepend` inside a
`Rails.configuration.to_prepare` block, so patches survive class reloading in
development. Two differ: the `Legislation` patch at the top of
`model_patches.rb` sits outside that block, and `patch_mailer_paths.rb` only
prepends the theme's mailer view path.

- **`model_patches.rb`** — the core of Right To Know's multi-jurisdiction
  support. Adds `PublicBody#jurisdiction` (derived from Alaveteli tags: `ACT`,
  `NSW`, `NT`, `QLD`, `SA`, `TAS`, `VIC`, `WA`, `federal`), and uses it to drive
  per-jurisdiction response deadlines (`reply_late_after_days`), working vs.
  calendar day counting, which FOI legislation (`foi`/`eir`/`gipa`/`rti`)
  applies, and whether internal review is offered (`no_internal_review?`).
  See the Authorities/Jurisdictions tables in `docs/authorities.md` for the full tag
  scheme — any change to jurisdiction logic should stay consistent with
  those tables.
- **`announcement_patches.rb`** — the backport of announcement styles and rich
  text from the unmerged upstream pull request (see the note at the top). It
  lists everything to delete once upstream releases it.
- **`controller_patches.rb`** — adds `HelpController#house_rules` and `#account_management` (the latter 404s unless `ENABLE_TWO_FACTOR_AUTH` is on), and patches `AlaveteliPro::PlansController` (adds
  the `coupon_preview` JSON endpoint, rate-limited per user, that live-previews
  a Stripe coupon's discount before checkout) and
  `AlaveteliPro::SubscriptionsController` (enforces a coupon's `interval`
  metadata restriction — see `docs/pro-subscriptions.md` — by halting
  via `before_action` redirect *before* a subscription is created, since
  checking `flash[:error]` after the fact would still charge the customer).
  Both halves must stay in sync: whatever the preview accepts, checkout must
  actually honour, and vice versa (`spec/coupon_preview_parity_spec.rb` guards
  this).
- **`helper_patches.rb`** — mixes the helpers in `lib/helpers/`
  (`AlaveteliPro::AlternativePriceTextHelper`, `AnnouncementStyleHelper` and
  `DeployedRevisionHelper`) into `ActionView::Base`.
  `DeployedRevisionHelper` reads the `REVISION` files that Capistrano and
  `themes:record_revision` write, for the commit lines on `/help/alaveteli`.
- **`patch_mailer_paths.rb`** — prepends theme mailer views onto
  `ActionMailer::Base`.
- **`job_patches.rb`**: re-declares `FoiAttachmentMaskJob`'s `unique` options
  to cap the runtime lock at 30 minutes and route runtime conflicts through
  `lib/mask_job_runtime_conflict.rb`, which clears stranded locks. `unique`
  replaces the options wholesale, so the host's `on_conflict: :log` is repeated
  there. See "Attachment masking" below and ADR-0005.
- **`report_patches.rb`**: prepends the modules in `lib/report_pending_review.rb`
  onto `InfoRequest`, `Comment`, `InfoRequestEvent` and `ReportsController` so
  that reporting a request or annotation hides it until an administrator reviews
  it. It also defines `ReindexReportedItemJob`, which updates the search index
  straight away, and the route for the thank-you page lives in
  `lib/config/custom-routes.rb`. The theme copy of
  `views/comments/_single_comment` (HTML and text) shows the pending-review
  placeholder, `views/reports/thanks.html.erb` is the thank-you page, and
  `views/request/hidden.html.erb` wraps the host's "Request has been removed"
  page in the standard column so it has a gutter on phones. See ADR-0008.
- **`no_internal_review_patches.rb`**: the backport of not offering internal
  review where it isn't available, from the unmerged upstream pull request
  (see the note at the top). It loads one patch per upstream commit from
  `lib/no_internal_review/`, and lists everything to delete once Right To Know
  runs a release that includes it. `PublicBody#no_internal_review?` itself
  stays in `model_patches.rb`.
- **`message_json_patches.rb`**: the backport of
  `/request/<url_title>/incoming/<id>.json` and `/outgoing/<id>.json`, from the
  unmerged upstream pull request (see the note at the top). It's off unless
  `ENABLE_MESSAGE_JSON` is `true` in `general.yml`. It only serves what a signed
  out visitor can read, adds `message_url` to message events in the
  existing JSON, and adds the new URLs to the `cached_urls` that
  `NotifyCacheJob` clears from Varnish.

`lib/customstates.rb` and `lib/help_page_history.rb` are not required by
`lib/alavetelitheme.rb` directly:
- `customstates.rb` is Alaveteli's documented extension point
  (`InfoRequestCustomStates` / `RequestControllerCustomStates`) for adding
  custom request states — currently a no-op template (falls back to core
  behaviour) plus an unused `transferred` example state.
- `help_page_history.rb` is required at the top of `controller_patches.rb`
  (a plain `require 'help_page_history'` on line 3, above and outside the
  `to_prepare` block). It builds the "view history of this page on GitHub"
  link shown on theme-overridden help pages, pointing at this repo's
  `production` branch.

### Views (`lib/views/`)

Mirrors the host app's controller/view directory structure
(`lib/views/<controller>/<action>.html.erb` or `_partial.html.erb`). Any file
here takes priority over the host's file of the same relative path. Notable
areas: `help/*` (AU-specific help copy — house rules, requesting, unhappy,
etc.), `alaveteli_pro/*` (Pro marketing pages and plan/pricing views, including
role-specific marketing partials under `pages/marketing_roles/`), `general/*`
(frontpage, nav, footer, meta tags), `request/*` (request page overrides).

### Assets (`app/assets/`)

Standard Rails asset pipeline layout, prepended ahead of the host's own asset
paths (see above). `lib/alavetelitheme.rb` also explicitly registers
`alaveteli_pro/coupon_preview.js` and `alaveteli_pro/advice_deadline.js` for
precompilation.

### Translations (`locale-theme/en/app.po`)

Theme-specific/overriding translation strings, checked before the host's own
`locale/` catalogue (see FastGettext wiring above).

### Deployment

Deployed via Capistrano 3, run from *this* repository against the host
Alaveteli codebase (`Capfile`, `config/deploy.rb`, `config/deploy/{staging,production}.rb`).
See `docs/deployment.md` for the full command list
(`bundle exec cap staging deploy`, `deploy:migrate`, `deploy:restart`,
`xapian:destroy_and_rebuild_index`) and the one-time server bootstrap
(shared config files Capistrano expects to already exist under `shared/`).
Server provisioning (not deployment) lives in the separate `infrastructure`
repo.

### Seeding test data (`script/seed_test_data.rb`)

Populates a development/test Alaveteli instance with realistic-but-safe data
(real public authority names/tags pulled from production's public CSV export,
but every authority gets a dummy `@example.com` request email; dummy requests
only). Run via `rails runner` from the **host app**, not this repo — see
"Seeding test data" in `docs/development.md` for exact commands and env vars
(`SEED_CSV_URL`, `SEED_CSV_PATH`, `SEED_BODIES_PER_TAG`,
`SEED_REBUILD_INDEX`). Refuses to run in `production`.

## Key domain knowledge

- **Jurisdictions**: Right To Know covers Federal plus all 8 AU states/territories,
  each with its own response deadline, working/calendar day counting, and
  governing legislation, all keyed off Alaveteli authority tags (see
  `model_patches.rb` and the Jurisdictions/Categories tables in `docs/authorities.md`).
  When adding a new jurisdiction, the "Adding more jurisdictions" section there
  lists every help page and view that also needs updating.
- **Authorities**: guidance on whether an agency warrants its own authority,
  state-name formatting conventions, request-email preference order, public
  notes, and short names is all in `docs/authorities.md` — read it
  before making bulk authority-data changes.
- **Pro coupons**: Stripe coupons restrict by product, not by individual price,
  so a monthly-only coupon can't be stopped from discounting the annual plan
  using Stripe's own `applies_to`. This theme layers its own restriction via
  a coupon `interval` metadata key, enforced identically in the checkout path
  and the live price-preview endpoint (both in `controller_patches.rb`). See
  `docs/pro-subscriptions.md`.
- **Account lifecycle**: an **unused account** is the host's `User.unused`
  scope (no content, no admin/pro role, no retained `user_sign_ins` row); it
  says nothing about whether the address was confirmed or the account banned. A
  **dormant account** is an unused account created more than two years ago that
  has not signed in within two years — exactly the cohort the host's
  `users:destroy_unused` cron would destroy, mirrored here by
  `DormantAccounts.scope` so the deletion pass and the notice can't disagree
  about who is at risk. A **never-confirmed account** has
  `email_confirmed = false` and can never be emailed, because
  `User#should_be_emailed?` requires confirmation. A **bounce** is the host's
  `email_bounced_at`, which only `script/handle-mail-replies` ever sets. Use
  those four terms rather than drifting to "inactive", "stale" or "abandoned".
  See `doc/adr/0003-dormant-account-deletion-is-three-ordered-passes.md`,
  `doc/adr/0004-bounces-arrive-at-the-blackhole-address.md`, and "Account
  housekeeping" in `docs/deployment.md`.
- **Attachment masking**: the **masking job** is the host's
  `FoiAttachmentMaskJob`, which applies censor rules to one attachment and sets
  `masked_at`; the wait page re-enqueues it until that is set. Its uniqueness
  strategy holds two Redis keys: the **enqueue lock** (`...:<digest>`), taken
  when the job is queued and released as it starts, and the **runtime lock**
  (`...:<digest>:runtime`), the only one held while the work runs. A
  **stranded lock** is a runtime lock with no in-flight job behind it, left by
  a hard death that skipped the release; `MaskJobRuntimeConflict` detects and
  clears those. See `doc/adr/0005-sidekiq-runs-without-a-systemd-watchdog.md`.
- **Disposable email checks**: a **disposable domain** is one UserCheck.com
  reports as `disposable` (a temporary-mail provider); a **relay domain** is a
  forwarding service such as SimpleLogin, and is scored separately and lower,
  because people use those legitimately. `lib/user_check.rb` registers three
  scoring methods on the host's `UserSpamScorer` only when `USERCHECK_API_KEY`
  is set, and sends **only the domain** of an address, never the rest. The host
  blocks sign-up, sign-in and email change above a score of 12 (not the 4 in
  `UserSpamScorer::DEFAULT_SPAM_SCORE_THRESHOLD`), so a disposable domain alone
  blocks. `DisposableAccounts` tags existing accounts `disposable_email` and
  does nothing else. See `doc/adr/0009-disposable-email-checks-send-only-the-domain.md`
  and "Disposable email domains" in `docs/deployment.md`.
- **Two factor authentication**: `ENABLE_TWO_FACTOR_AUTH` gates enrolment, backup
  codes and the password-change challenge, not sign in. A **reset** is Ben
  removing it from the Rails console after an identity check (`user.disable_otp`,
  then `save`); **disabling** is the person doing it from their own signed in
  session. There is no self-service recovery route. Administrators are not required to enrol. See
  `doc/adr/0010-two-factor-recovery-is-a-manual-reset.md`,
  `doc/two-factor-reset-runbook.md` and `/help/account_management`.

## Working with AI tools

- If the human's premise or approach looks wrong, say so before proceeding.
  Don't silently go along with it to avoid friction.
- Don't add abstractions, refactors, or generality beyond what was asked —
  this is theme/patch code overriding a much larger host app, so unrequested
  restructuring is especially likely to drift from what the host expects. Do
  offer to DRY up genuine repetition if it will make the code easier to
  understand.
- Prefer testing reality over mocking internals. The existing specs exercise
  real controllers/routes/views against StripeMock (a full fake Stripe, not a
  stub of app code), and that is the pattern to follow for new specs. Note
  that `spec/features/screenshots_feature.rb` is not that pattern: it is not
  named `_spec.rb`, so a default rspec run skips it, and it needs extra host
  gems, Chrome libraries and `config/general.yml` changes before it runs (see
  "Refreshing the Pro page screenshots" in `docs/pro-subscriptions.md`). But be pragmatic, not
  dogmatic: the existing suite does stub when the real alternative is
  genuinely worse, e.g. the rate limiter double in
  `coupon_preview_rate_limit_spec.rb` (the real limiter is PStore-backed
  shared state that `spec_helper` doesn't reset, which would make specs
  order-dependent) and the "expired coupon" double in
  `coupon_preview_spec.rb` (not a state StripeMock can construct). When you do
  reach for a stub, say why in a comment, the way those specs do, so a future
  reader can tell "chose not to test reality here, and here's the reason" from
  "didn't think to."
- Keep responses proportional to the question. A simple question gets a
  direct answer, not a wall of caveats.
- If a request could reasonably expand scope, list the extra ideas as bullets
  up front, separate from the implementation, then wait.
- If a request doesn't narrow the implementation down to one reasonable
  choice (e.g. exactly how a jurisdiction rule or a coupon restriction should
  behave), ask which behaviour is wanted before writing code — give a terse
  list of options with pros/cons rather than building for every
  interpretation.
- Check the ADRs in `doc/adr/` for past cross-cutting decisions before assuming
  in an unfamiliar area of the repo; add a new ADR there (rather than
  repeating it in multiple places) when a decision spans multiple files.
- When a commit message body covers more than one distinct point, use a
  markdown bullet list rather than one flowing paragraph.
- Don't rely on this file for the org-wide contributing rules or agent
  conventions, they change and a copy here would drift. Fetch the current ones
  before opening a PR or an issue:

  `curl -fsSL https://raw.githubusercontent.com/openaustralia/.github/main/.github/CONTRIBUTING.md`

  `curl -fsSL https://raw.githubusercontent.com/openaustralia/.github/main/AGENTS.md`

  Any equivalent fetch of those URLs works (web fetch, or `gh api` if the
  GitHub CLI is installed); don't assume a particular tool is present.

  The PR and issue templates are org-level too, in the same repo under
  `.github/PULL_REQUEST_TEMPLATE.md` and `.github/ISSUE_TEMPLATE/`. Fill in the
  PR template rather than writing a freeform description. Between them they
  cover branch naming, draft PRs and assignees, DCO sign-off, AI disclosure,
  Australian English and no-em-dash style, staging commits rather than making
  them, standing-approval and allow-pattern scoping, issue drafting, and
  word-wrapping in PR/issue bodies, so don't restate any of that here.
- What is repo-specific, and overrides the org guide: branch from `staging` and
  target `staging`. This repo has no `main` branch, and the org guide names
  Right to Know as a project with its own workflow, so its "aim pull requests
  at `main`" does not apply. See "Contributing" in `README.md`.
- Never fabricate citations, figures, or URLs (e.g. authority names, request
  emails, legislation names) — say when something's unverified rather than
  guessing.
- Never commit real personal details, credentials, or secrets; use fictional
  placeholders in specs, `script/seed_test_data.rb` output, and examples
  (Australian Privacy Principles apply here as much as anywhere else in OAF).
- Keep all copy, help text, and authority notes non-partisan — Right To Know
  reports FOI activity and authority information neutrally, never implying
  endorsement or criticism of any agency, party, or position.

## Agent skills

Per-repo configuration for the mattpocock engineering skills (`/triage`,
`/to-tickets`, `/to-spec`, `/wayfinder`, `/domain-modeling` and friends). The
files under `.agents/` are what those skills read; edit them directly rather
than re-running the setup skill.

### Issue tracker

Issues live as GitHub issues in this repo, driven with the `gh` CLI. Note that
the Alaveteli fork this theme is loaded into has GitHub Issues disabled, so work
on the host app is tracked here too. See `.agents/issue-tracker.md`.

### Triage labels

The five canonical triage roles map to `needs-triage`, `needs-info`,
`ready-for-agent`, `ready-for-human` and `wontfix`. See
`.agents/triage-labels.md`.

### Domain docs

Single-context. The glossary role is played by "Key domain knowledge" above
plus `docs/authorities.md` and `docs/pro-subscriptions.md` for vocabulary; decision records are ADRs in `doc/adr/`
(singular `doc/`, since `docs/` is reserved for application material). See
`.agents/domain.md`.
