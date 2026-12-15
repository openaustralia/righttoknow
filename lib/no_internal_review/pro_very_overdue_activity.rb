# frozen_string_literal: true

module NoInternalReview
  # Not in upstream mysociety/alaveteli#9777, which leaves this out (see
  # lib/no_internal_review_patches.rb): the Pro dashboard's very overdue item
  # suggests an internal review, so suggest a normal followup instead for
  # authorities without one.
  module ProVeryOverdueActivityPatch
    def call_to_action
      return super unless event.info_request.public_body.no_internal_review?

      _('Send a followup')
    end

    def call_to_action_url
      return super unless event.info_request.public_body.no_internal_review?

      new_request_followup_path(event.info_request.url_title, anchor: 'followup')
    end
  end
end

Rails.configuration.to_prepare do
  patch = NoInternalReview::ProVeryOverdueActivityPatch
  target = AlaveteliPro::ActivityList::VeryOverdue
  target.prepend(patch) unless target.ancestors.include?(patch)
end
