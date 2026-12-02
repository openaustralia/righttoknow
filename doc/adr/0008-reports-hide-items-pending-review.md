# Reports hide requests and annotations until an administrator reviews them

Alaveteli's report button only queues an item for administrators; it stays
public until one gets to it, which can leave highly sensitive material online
for hours or days. Since #1137, reporting a request or an annotation takes it
offline immediately, and the administrator then reinstates it, hides it for
good, or contacts the person who reported it.

The behaviour lives in the theme (`lib/report_pending_review.rb`, wired by
`lib/report_patches.rb`), not upstream, because the production fork won't
deploy an unaccepted upstream change and this is a policy choice, not a
general Alaveteli default.

- **Requests** drop to prominence `hidden` with a fixed, neutral
  `prominence_reason` ("It has been reported and is pending review by an
  administrator."). It doesn't repeat the reporter's reason publicly. A request
  an administrator already restricted (`requester_only` or `hidden`) is left
  alone, including its reason.
- **Annotations** only have `visible` true or false, no reason. A hidden
  annotation is "pending review" while it is hidden and `attention_requested`
  is still set. The host skips invisible annotations when rendering the request
  page, so `InfoRequestEvent#visible` is patched to let a pending annotation
  through, and the theme copy of `comments/_single_comment` (HTML and text)
  shows only the pending-review line, never the body. Body-hiding is enforced
  by that partial alone, so `spec/report_auto_hide_spec.rb` checks both
  formats.
- **Administrators resolve an annotation by clearing "Admin attention
  requested"** on the admin edit form, the same flag that empties the admin
  queue. To reinstate, they also set it visible; to hide for good they leave it
  hidden. On a request they edit the prominence and clear the reason text
  themselves, or the "pending review" wording stays on a request they have
  reinstated.
- **The search index is updated straight away.** The host only updates it from
  a cron job every five minutes, so a hidden item would stay in search results
  and listings until the next run, even though its page was already blocked.
  Reporting now enqueues `ReindexReportedItemJob` on the `xapian` queue, which
  Sidekiq limits to one worker, once the report's transaction has committed. It
  runs the host's own `ActsAsXapian.update_index`, so the item leaves search in
  about a second. It deliberately does not take the cron's
  `change-xapian-database.lock`: that lock's path is relative to the deployed
  `current` directory and its mechanism lives in the infrastructure repo, so
  reproducing it from Ruby would risk a lock that guards nothing. Two host
  behaviours cover the cases that matter. `update_index` aborts while the
  daily compaction (about 01:31) has left a `<db>.new` directory, and it fails
  on the Xapian write lock before it touches the queue. Both leave the queued
  rows in place, so the job retries twice and then gives up with a warning, and
  the next cron run indexes the item. Two cases are not covered. An error while
  indexing a single item is logged and that row dropped by the host, so
  nothing retries it and the item can stay in search until the next full
  rebuild. And a collision with a cron run can fail that cron run once, which
  only alerts Sentry after two failures in a row. Sidekiq has to be restarted
  on deploy to know the new job class.
- **Varnish is purged once the hide has committed.** Right to Know runs Varnish,
  which keeps anonymous request pages for up to an hour and relies on
  `NotifyCacheJob` to withdraw them. An administrator's edit to
  `requester_only` clears it because the admin form saves the change first and
  then logs an event, and the event's `after_create` hook queues the purge. A
  report logs its event inside the transaction that also hides the item, and
  `NotifyCacheJob` is queued immediately rather than after the commit, so that
  purge can run first and Varnish then fetches and keeps the still public page
  again. `ReportPendingReview.refresh_soon` queues one more purge after the
  commit, next to the index job, and `spec/report_auto_hide_spec.rb` checks the
  order. Two limits remain, both shared with an administrator's own hide. A
  browser that already has the page can keep it for the rest of the hour,
  because the host sends `Cache-Control: public, max-age=3600` and the VCL does
  not rewrite it. And a purge that Sidekiq drops is only caught when the VCL's
  one-hour cap on cached objects runs out. Whether Cloudflare caches the HTML
  in front of Varnish is unverified.
- **The reporter lands on a thank-you page.** The host redirects back to the
  item, which is hidden by then, so a request reporter saw "Request has been
  removed". A recorded report now redirects to
  `/request/:request_url_title/report/thanks` ("Thank you for your report"),
  with a link back to the request only for an annotation. It is a redirect and a
  GET rather than a page rendered from the POST, so refreshing doesn't resubmit
  and the reporter's message never ends up in page links. Only a recorded report
  is handled; no reason, signed out and already reported stay with the host, and
  `ReportsController#create` is mirrored by three checks that the specs cover.
- **The "Request has been removed" page gets a gutter.** More people now land
  on it, and the host's view puts its text straight under the request
  controller's nested grid row, whose negative left margin left it touching the
  screen edge on a phone. The theme copy of `request/hidden` adds the standard
  row and column, as the host's own report form does.
- **Every report reason triggers the hide.** Any logged-in account can
  therefore take down any request or annotation instantly, including with
  "Other" or "Vexatious". We accepted that: the admin queue already records who
  reported and why, and false reports are reinstated. If one account abuses
  it, the options are a rate limit or limiting the trigger to privacy and
  defamation reasons.
- **No re-report after reinstating.** The host never clears
  `attention_requested`, so a reinstated item can't be reported again. That is
  unchanged host behaviour, left alone on purpose.

Before building this we checked production with a read-only Metabase query on
2026-12-01 (comments grouped by `visible` and `attention_requested`): 38 hidden,
none flagged, and 3,796 visible, none flagged. Existing admin-hidden annotations
therefore don't suddenly show a pending-review notice. Re-run the query if this
ships much later.

_Decided 2026-12-01._
