# frozen_string_literal: true

# Not offering internal review where it isn't available, backported from the
# unmerged upstream change https://github.com/mysociety/alaveteli/pull/9777.
# Each patch in lib/no_internal_review, and each view that says it's
# backported from that change, comes from one upstream commit, named in the
# commit that added it.
#
# Once Right To Know runs an Alaveteli release that includes that change,
# delete everything this backport added: this file, its `require` in
# lib/alavetelitheme.rb, the lib/no_internal_review directory, the backported
# views (`grep -rl 'alaveteli#9777' lib/views`) and the
# spec/no_internal_review_backport directory.
# spec/no_internal_review_backport/still_needed_spec.rb fails as a reminder once
# the host defines PublicBody#no_internal_review? itself. Until then,
# spec/no_internal_review_backport/host_unchanged_spec.rb fails if an Alaveteli
# upgrade changes a host file that the backport copies, which would otherwise
# hide that change.
#
# Two patches go beyond upstream, which has the same gaps: the followups
# controller also refuses what_doing=internal_review sent by hand to create or
# preview, and lib/no_internal_review/pro_very_overdue_activity.rb stops the Pro
# dashboard suggesting an internal review. Once upstream is in, check whether it
# covers them before deleting those too.
#
# Keep PublicBody#no_internal_review? in lib/model_patches.rb, which also
# answers by jurisdiction, where upstream's only checks the tag.
Dir[File.expand_path('no_internal_review/*.rb', __dir__)].each do |patch|
  require patch
end
