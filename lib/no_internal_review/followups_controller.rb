# frozen_string_literal: true

module NoInternalReview
  # Backported from mysociety/alaveteli#9777 (see lib/no_internal_review_patches.rb):
  # for authorities without internal review, treat a followup as a normal one
  # even if internal_review=1 is given, for example from an old link.
  module FollowupsControllerPatch
    private

    def set_internal_review
      super
      @internal_review = false if @info_request.public_body.no_internal_review?
    end
  end
end

Rails.configuration.to_prepare do
  patch = NoInternalReview::FollowupsControllerPatch
  FollowupsController.prepend(patch) unless FollowupsController.ancestors.include?(patch)
end
