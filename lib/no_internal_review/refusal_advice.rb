# frozen_string_literal: true

module NoInternalReview
  # Backported from mysociety/alaveteli#9777 (see lib/no_internal_review_patches.rb):
  # leave out refusal advice actions that lead to an internal review for
  # authorities without internal review.
  module RefusalAdvicePatch
    def actions
      super.reject do |action|
        action.target[:internal] == 'internal_review' &&
          info_request&.public_body&.no_internal_review?
      end
    end
  end
end

Rails.configuration.to_prepare do
  patch = NoInternalReview::RefusalAdvicePatch
  RefusalAdvice.prepend(patch) unless RefusalAdvice.ancestors.include?(patch)
end
