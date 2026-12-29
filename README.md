<p align="center">
  <a href="https://www.righttoknow.org.au"><img src="docs/images/readme-banner.png" width="100%" alt="Right to Know: get answers from government and the public sector"></a>
</p>

<h3 align="center">Make and browse Freedom of Information (FOI) requests in Australia</h3>

<p align="center"><a href="https://www.righttoknow.org.au/">Right to Know</a> is powered by the open source FOI request platform <a href="https://alaveteli.org/">Alaveteli</a>.</p>

<p align="center">
  <a href="https://www.righttoknow.org.au"><b>Website</b></a> ·
  <a href="#getting-started">Getting started</a> ·
  <a href="#documentation">Documentation</a> ·
  <a href="docs/authorities.md">Authorities</a> ·
  <a href="#contributing">Contributing</a> ·
  <a href="#support-our-work">Support our work</a>
</p>

<p align="center">
  <a href="https://github.com/openaustralia/righttoknow/actions/workflows/rubocop.yml"><img src="https://img.shields.io/github/actions/workflow/status/openaustralia/righttoknow/rubocop.yml?branch=staging&amp;style=flat-square&amp;label=lint" alt="Lint status"></a>
  <a href="MIT-LICENSE"><img src="https://img.shields.io/badge/licence-MIT-04404f?style=flat-square" alt="Licence: MIT"></a>
</p>

## Introduction

The government is funded by public money - you have a right to know how it's spent.

Right to Know helps you make Freedom of Information requests and publishes the answers for everyone to read. Choose the public authority you want information from, then write a brief note describing what you want to know. We will send your request to the public authority. Your request and any response are automatically collected in the Right to Know library and published on the website for anyone to find and read.

By law, almost all public authorities have to respond. The response will either contain the information you want, or give a valid legal reason why it must be kept confidential.

### What this repository is

This repository contains the theme package for Alaveteli for the Australian
deployment. If you find a problem with Right to Know, please report it to this
repository's
[issue tracker](https://github.com/openaustralia/righttoknow/issues).

If you'd like to adjust the look and feel of Right to Know, or to update copy like that found on the help pages, this is the place to make those changes.

<a id="development-environment"></a>

## Getting started

This repository is an Alaveteli *theme* - it runs inside
[our fork of Alaveteli](https://github.com/openaustralia/alaveteli). You don't
need to check anything else out, though: the development environment below
clones Alaveteli for you (the `staging` branch by default) and wires this
theme into it, along with a working development configuration.

The stack matches Alaveteli's own Docker environment: Rails app, Sidekiq,
PostgreSQL, Redis, and [MailHog](https://github.com/mailhog/MailHog) to catch
outgoing email (at <http://localhost:1080>).

With Docker and `make`, that's:

```bash
git clone https://github.com/openaustralia/righttoknow.git
cd righttoknow
make up       # build, clone Alaveteli, migrate, seed, then start the site at http://localhost:3000
```

Run this theme's specs with `make test`. [Development](docs/development.md) covers loading realistic test data.

<details>
<summary><a id="option-1-dev-container-recommended"></a><b>Option 1: Dev Container (recommended)</b></summary>
<br>

Works with [VS Code](https://code.visualstudio.com/docs/devcontainers/containers)
(needs Docker installed) or [GitHub Codespaces](https://github.com/features/codespaces)
(needs nothing installed at all).

1. Open this repository in VS Code and choose **Reopen in Container** when
   prompted (or create a Codespace on GitHub).
2. Wait for setup to finish - the first run clones Alaveteli, installs gems,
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

</details>

<details>
<summary><a id="option-2-docker--make"></a><b>Option 2: Docker + Make</b></summary>
<br>

The same stack without VS Code - just Docker and `make`:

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

</details>

<details>
<summary><a id="option-3-manual-setup"></a><b>Option 3: Manual setup</b></summary>
<br>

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

</details>

<details>
<summary><a id="if-the-app-wont-start"></a><b>If the app won't start</b></summary>
<br>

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

</details>

<a id="development"></a>

## Working with Alaveteli

At present, we [use a fork of Alaveteli](https://github.com/openaustralia/alaveteli) which contains minor changes to the core to support us. Our plan is to transition to using upstream as soon as possible.

To find out which version of Alaveteli a site is currently running, ask the site
rather than this README, which would only go stale:

- Production: <https://www.righttoknow.org.au/version.json>
- Staging: <https://www-staging.righttoknow.org.au/version.json>

If there is a fix or enhancement that is not specific to Right to Know/Australia changes should be submitted to the upstream [Alaveteli repository](https://github.com/mysociety/alaveteli) via a pull request. In the vast majority of cases we will not deploy a fix until it's been accepted upstream. This ensures we're all using the same code as much as possible.

There are three exceptions for now, which this theme carries until upstream releases them:

- Announcement styles and rich text, from [pull request 9644](https://github.com/mysociety/alaveteli/pull/9644). It adds two migrations, which run with the host's (`rake db:migrate` or `cap deploy:migrate`). See `lib/announcement_patches.rb` for what to delete when upstream releases it.
- Not offering internal review where it isn't available, from [pull request 9777](https://github.com/mysociety/alaveteli/pull/9777). See `lib/no_internal_review_patches.rb` for what to delete once Right to Know runs a release that includes it.
- JSON for a single message of a request, from [pull request 9873](https://github.com/mysociety/alaveteli/pull/9873). It's off unless `ENABLE_MESSAGE_JSON: true` is set in `general.yml`. See `lib/message_json_patches.rb` for what to delete once Right to Know runs a release that includes it.

## Documentation

- [Development](docs/development.md): <a id="seeding-test-data"></a>[Seeding test data](docs/development.md#seeding-test-data)
- <a id="authorities"></a>[Authorities](docs/authorities.md): <a id="adding-new-authorities"></a>[Adding new authorities](docs/authorities.md#adding-new-authorities), <a id="should-an-agency-be-added"></a>[Should an agency be added?](docs/authorities.md#should-an-agency-be-added), <a id="format-of-state-name-in-authority-names"></a>[Format of state name in authority names](docs/authorities.md#format-of-state-name-in-authority-names), <a id="request-email"></a>[Request email](docs/authorities.md#request-email), <a id="public-notes"></a>[Public notes](docs/authorities.md#public-notes), <a id="short-name"></a>[Short name](docs/authorities.md#short-name), <a id="removing-an-authority"></a>[Removing an authority](docs/authorities.md#removing-an-authority), <a id="jurisdictions"></a>[Jurisdictions](docs/authorities.md#jurisdictions), <a id="categories"></a>[Categories](docs/authorities.md#categories), <a id="federal"></a>[Federal](docs/authorities.md#federal), <a id="state-and-territory"></a>[State and Territory](docs/authorities.md#state-and-territory), <a id="local"></a>[Local](docs/authorities.md#local), <a id="adding-more-jurisdictions"></a>[Adding more jurisdictions](docs/authorities.md#adding-more-jurisdictions)
- <a id="pro-subscriptions"></a>[Pro subscriptions](docs/pro-subscriptions.md): <a id="restricting-a-coupon-to-a-billing-interval"></a>[Restricting a coupon to a billing interval](docs/pro-subscriptions.md#restricting-a-coupon-to-a-billing-interval), <a id="promotion-codes"></a>[Promotion codes](docs/pro-subscriptions.md#promotion-codes), <a id="refreshing-the-pro-page-screenshots"></a>[Refreshing the Pro page screenshots](docs/pro-subscriptions.md#refreshing-the-pro-page-screenshots)
- <a id="deployment"></a>[Deployment](docs/deployment.md): <a id="prerequisites"></a>[Prerequisites](docs/deployment.md#prerequisites), <a id="deploy-commands"></a>[Deploy commands](docs/deployment.md#deploy-commands), <a id="first-time-server-setup"></a>[First-time server setup](docs/deployment.md#first-time-server-setup), <a id="account-housekeeping"></a>[Account housekeeping](docs/deployment.md#account-housekeeping), <a id="disposable-email-domains"></a>[Disposable email domains](docs/deployment.md#disposable-email-domains), <a id="two-factor-authentication"></a>[Two factor authentication](docs/deployment.md#two-factor-authentication), <a id="whatismyip-trust-boundary-check"></a>[whatismyip trust-boundary check](docs/deployment.md#whatismyip-trust-boundary-check)
- [Two factor reset runbook](doc/two-factor-reset-runbook.md): what to do when someone has lost both their authenticator app and their backup codes
- [AGENTS.md](AGENTS.md): working knowledge of the codebase for AI coding agents, and a useful orientation for people too
- [Architecture decision records](doc/adr)

## Contributing

If you want to modify the customised look and feel of Right to Know then you
should edit this repository. However, if it's something more general you probably
want to edit the upstream
[core Alaveteli software](https://github.com/mysociety/alaveteli/).

To contribute an enhancement or a fix to this theme:

- Fork the project on GitHub.
- Make a topic branch from the `staging` branch.
- Make your changes and test.
- Commit the changes without making changes to any files that aren't related to your enhancement or fix.
- Send a pull request against the `staging` branch.

This repository follows the OpenAustralia Foundation's [contributing guide](https://github.com/openaustralia/.github/blob/main/.github/CONTRIBUTING.md), which covers branches, pull requests, sign-off and how to disclose help from AI tools. Report a bug or suggest a feature in [GitHub issues](https://github.com/openaustralia/righttoknow/issues).

<a href="https://github.com/openaustralia/righttoknow/graphs/contributors"><img src="https://contrib.rocks/image?repo=openaustralia/righttoknow&amp;max=24&amp;columns=12" alt="People who have contributed to Right to Know"></a>

## Support our work

We're powered by donations from people like you. Your donations keep Right to Know running.

<a href="https://donate.oaf.org.au"><img src="https://img.shields.io/badge/Donate-800000?style=for-the-badge" alt="Donate"></a>
<a href="https://github.com/sponsors/openaustralia"><img src="https://img.shields.io/badge/Sponsor_on_GitHub-24292f?style=for-the-badge&amp;logo=githubsponsors" alt="Sponsor on GitHub"></a>

<sub>OpenAustralia Foundation is an online library and a charity registered with [ACNC](https://www.acnc.gov.au/charity/charities/6bf25724-39af-e811-a960-000d3ad24282/profile), endorsed for charity tax concessions. At this time, donations are **not** tax deductible.</sub>

## Credits

Right to Know is part of the [OpenAustralia Foundation](https://oaf.org.au) collection. It was developed with software by the UK organisation [mySociety](https://www.mysociety.org) and made possible by a donation from Guy King.

This project is tested with [BrowserStack](https://www.browserstack.com).

## Licence

This theme is under the MIT licence. See [MIT-LICENSE](MIT-LICENSE) for the full terms.
