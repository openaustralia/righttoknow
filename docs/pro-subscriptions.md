# Pro subscriptions

## Restricting a coupon to a billing interval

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

With `interval` set, [`lib/controller_patches.rb`](../lib/controller_patches.rb)
blocks the coupon at checkout on a non-matching plan (before any subscription is
created) and the live plan-page price preview refuses it too, so a discount is
never advertised that checkout would then reject.

For extra defence-in-depth you can also set the coupon's native `applies_to`
products to the Pro product; this stops it discounting any other product, though
it still can't separate monthly from annual.

## Promotion codes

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

## Refreshing the Pro page screenshots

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
