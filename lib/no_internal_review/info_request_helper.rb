# frozen_string_literal: true

module NoInternalReview
  # Backported from mysociety/alaveteli#9777 (see lib/no_internal_review_patches.rb):
  # the host's text for a long overdue request, without its "You can complain
  # by requesting an internal review" for authorities without internal review.
  module InfoRequestHelperPatch
    def status_text_waiting_response_very_overdue(info_request, opts = {})
      return super unless info_request.public_body.no_internal_review?

      str = _('Response to this request is <strong>long overdue</strong>.')
      str += ' '
      str += if info_request.public_body.not_subject_to_law?
               _('Although not legally required to do so, we would have ' \
                 'expected {{public_body_link}} to have responded by now',
                 public_body_link: public_body_link(info_request.public_body))
             else
               _('By law, under all circumstances, {{public_body_link}} should ' \
                 'have responded by now',
                 public_body_link: public_body_link(info_request.public_body))
             end
      str += ' '
      str += '('
      str += details_help_link(info_request.public_body)
      str += ').'
      str
    end
  end
end

Rails.configuration.to_prepare do
  patch = NoInternalReview::InfoRequestHelperPatch
  InfoRequestHelper.prepend(patch) unless InfoRequestHelper.ancestors.include?(patch)
end
