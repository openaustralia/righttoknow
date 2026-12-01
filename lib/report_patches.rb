# frozen_string_literal: true

require File.expand_path('report_pending_review.rb', __dir__)

# See report_pending_review.rb and
# doc/adr/0008-reports-hide-items-pending-review.md (#1137).
Rails.configuration.to_prepare do
  Object.send(:remove_const, :ReindexReportedItemJob) if Object.const_defined?(:ReindexReportedItemJob, false)

  # Brings the search index up to date right after something is reported, so a
  # hidden item leaves search results and listings straight away rather than at
  # the next five-minute cron run. It runs on the xapian queue, which Sidekiq
  # limits to one worker, and gives up quietly if the index is busy (the cron
  # run is the backstop) rather than raising errors nobody can act on.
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
