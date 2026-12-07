# frozen_string_literal: true

require File.expand_path('report_pending_review.rb', __dir__)

# See report_pending_review.rb and
# doc/adr/0008-reports-hide-items-pending-review.md (#1137).
Rails.configuration.to_prepare do
  Object.send(:remove_const, :ReindexReportedItemJob) if Object.const_defined?(:ReindexReportedItemJob, false)

  # Brings the search index up to date right after something is reported, so a
  # hidden item leaves search results and listings straight away rather than at
  # the next five-minute cron run. It runs on the xapian queue, which Sidekiq
  # limits to one worker.
  #
  # It does not take the cron's change-xapian-database.lock, whose path and
  # mechanism live in the infrastructure repo. Instead it leans on two host
  # behaviours. update_index refuses to run while compaction has left a
  # "<db>.new" directory, and it fails on the Xapian write lock before it
  # touches the queue. Both leave the queued rows for the next cron run, so the
  # job retries a few times and then gives up quietly. An error while indexing a
  # single item is different: the host logs it and drops that row, so neither
  # this job nor cron retries it (see doc/adr/0008).
  # rubocop:disable Lint/ConstantDefinitionInBlock
  class ReindexReportedItemJob < ApplicationJob
    queue_as :xapian

    retry_on StandardError, wait: 1.minute, attempts: 3 do |job, error|
      Rails.logger.warn(
        "#{job.class.name} gave up, the next cron index update will catch " \
        "up: #{error.class}: #{error.message}"
      )
    end

    def perform
      ActsAsXapian.update_index
    end
    # rubocop:enable Lint/ConstantDefinitionInBlock
  end

  {
    InfoRequest => ReportPendingReview::InfoRequestReport,
    Comment => ReportPendingReview::CommentReport,
    InfoRequestEvent => ReportPendingReview::EventVisibility,
    ReportsController => ReportPendingReview::ReportThanks
  }.each do |klass, patch|
    klass.prepend(patch) unless klass.ancestors.include?(patch)
  end
end
