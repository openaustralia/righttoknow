# frozen_string_literal: true

module NoInternalReview
  # Backported from mysociety/alaveteli#9777 (see lib/no_internal_review_patches.rb):
  # for authorities without internal review, treat a followup as a normal one
  # even if internal_review=1 is given, for example from an old link.
  #
  # Not in upstream: also refuse what_doing=internal_review sent by hand to
  # create or preview, which the host takes from the form as it is.
  module FollowupsControllerPatch
    private

    def set_internal_review
      super
      @internal_review = false if @info_request.public_body.no_internal_review?
    end

    def outgoing_message_params
      permitted = super
      return permitted unless @info_request.public_body.no_internal_review? &&
                              permitted[:what_doing] == 'internal_review'

      permitted.merge(what_doing: 'normal_sort')
    end
  end
end

Rails.configuration.to_prepare do
  patch = NoInternalReview::FollowupsControllerPatch
  FollowupsController.prepend(patch) unless FollowupsController.ancestors.include?(patch)
end
