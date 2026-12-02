# frozen_string_literal: true

# Reporting a request or annotation hides it until an administrator has
# reviewed it (#1137). See doc/adr/0008-reports-hide-items-pending-review.md.
#
# These are plain modules, required once, and prepended onto the host classes
# from report_patches.rb inside to_prepare so the patch survives reloading.
module ReportPendingReview
  REQUEST_REASON = 'It has been reported and is pending review by an ' \
                   'administrator.'

  # Takes a hidden item out of search and out of Varnish straight away.
  #
  # The host only updates the search index from a cron job every five minutes,
  # so a hidden item would stay in search results and listings until the next
  # run. Varnish keeps anonymous request pages for up to an hour. The host
  # purges it from the event it logs, which is how an administrator's change to
  # requester_only clears it, but it queues that purge inside the report's
  # transaction. It can run before the hide commits, and Varnish then fetches
  # the still public page and keeps it again. So both are queued once the
  # transaction has committed. NotifyCacheJob does nothing without
  # VARNISH_HOSTS, as in development.
  def self.refresh_soon(item)
    ActiveRecord.after_all_transactions_commit do
      NotifyCacheJob.perform_later(item)
      ReindexReportedItemJob.perform_later
    end
  end

  # Hides a request when it is reported.
  module InfoRequestReport
    # The host queues the request for administrators; we also take it offline.
    # Only a request that is still public is changed, so a restriction an
    # administrator set (and its reason) is never overwritten.
    def report!(reason, message, user)
      ActiveRecord::Base.transaction do
        super
        if %w[normal backpage].include?(read_attribute(:prominence))
          update!(prominence: 'hidden',
                  prominence_reason: REQUEST_REASON)
          ReportPendingReview.refresh_soon(self)
        end
      end
    end
  end

  # Hides an annotation when it is reported.
  module CommentReport
    def report!(reason, message, user)
      ActiveRecord::Base.transaction do
        super
        # The host only logs the report when someone is named, and hide needs
        # an editor, so an anonymous call is left as the host handles it.
        if user && visible?
          hide(editor: user)
          ReportPendingReview.refresh_soon(self)
        end
      end
    end

    # A reported annotation stays flagged until an administrator clears
    # "Admin attention requested", the same flag that drives the admin queue.
    def pending_review?
      hidden? && attention_requested?
    end
  end

  # Lets a pending-review annotation's event through to the page.
  module EventVisibility
    # The request page skips invisible comments entirely. A comment awaiting
    # review is let through so comments/_single_comment can show a placeholder
    # in place of its body.
    def visible
      super || (event_type == 'comment' && comment.pending_review?)
    end
  end

  # The reporter lands on a thank-you page instead of the host's redirect to
  # the item, which is hidden by then and so shows "Request has been removed".
  # Only a report that is actually recorded is handled here; every other
  # outcome (no reason, signed out, already reported) stays with the host. The
  # page is a GET after a redirect, not rendered from the POST, so refreshing
  # doesn't resubmit and the reporter's message never ends up in page links.
  module ReportThanks
    def create
      return super unless report_will_be_recorded?

      @reportable.report!(@reason, @message, @user)
      redirect_to request_report_thanks_path(@info_request.url_title,
                                             comment_id: @comment&.id)
    end

    # Generic wording only, so it is safe to show for any request. The host's
    # before_actions have already loaded @info_request and @comment.
    def thanks
      @title = _('Thank you for your report')
    end

    private

    # Mirrors the checks in the host's ReportsController#create.
    def report_will_be_recorded?
      @reason = params[:reason]
      @message = params[:message] || ''
      !@reason.to_s.empty? && authenticated? &&
        !@info_request.attention_requested
    end
  end
end
