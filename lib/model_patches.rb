# frozen_string_literal: true

# Add a callback - to be executed before each request in development,
# and at startup in production - to patch existing app classes.
# Doing so in init/environment.rb wouldn't work in development, since
# classes are reloaded, but initialization is not run each time.
# See http://stackoverflow.com/questions/7072758/plugin-not-reloading-in-development-mode
#
require_dependency 'legislation'

Legislation.class_eval do
  def self.all
    [
      new(
        key: 'foi',
        short: _('FOI'),
        full: _('Freedom of Information'),
        with_a: _('A Freedom of Information request'),
        act: _('Freedom of Information Act'),
        refusals: refusals['foi']
      ),
      new(
        key: 'eir',
        short: _('EIR'),
        full: _('Environmental Information Regulations'),
        with_a: _('An Environmental Information request'),
        act: _('Environmental Information Regulations'),
        refusals: refusals['eir']
      ),
      new(
        key: 'gipa',
        short: _('GIPA'),
        full: _('Government Information (Public Access)'),
        with_a: _('A Government Information (Public Access) request'),
        act: _('Government Information (Public Access) Act'),
        refusals: refusals['gipa'] || []
      ),
      new(
        key: 'rti',
        short: _('RTI'),
        full: _('Right to Information'),
        with_a: _('A Right to Information request'),
        act: _('Right to Information Act'),
        refusals: refusals['rti'] || []
      )
    ]
  end
end

Rails.configuration.to_prepare do
  PublicBody.class_eval do
    def jurisdiction
      if has_tag?('ACT')
        :act
      elsif has_tag?('NSW')
        :nsw
      elsif has_tag?('NT')
        :nt
      elsif has_tag?('QLD')
        :qld
      elsif has_tag?('SA')
        :sa
      elsif has_tag?('TAS')
        :tas
      elsif has_tag?('VIC')
        :vic
      elsif has_tag?('WA')
        :wa
      elsif has_tag?('federal')
        :federal
      end
    end

    def reply_late_after_days
      case jurisdiction
      when :nsw, :tas
        20
      when :qld
        25
      when :federal, :act, :nt, :sa
        30
      when :vic, :wa
        45
      else
        AlaveteliConfiguration.reply_late_after_days
      end
    end

    def working_or_calendar_days
      case jurisdiction
      when :nsw, :tas, :qld
        'working'
      else
        'calendar'
      end
    end

    # Alaveteli stops offering an internal review when this is true. Older
    # Alaveteli versions never call this method, so this theme backports the
    # change that does (see lib/no_internal_review_patches.rb). Newer versions
    # only check the tag, and this replaces that version rather than wrapping
    # it, so check the tag here too.
    #
    # Some jurisdictions have no internal review stage at all:
    #
    # Victoria: s 16 of the FOI Amendment (Freedom of Information Commissioner)
    # Act 2012 (No. 6/2012) replaced s 51, the internal review provision, from
    # 1 December 2012, leaving review by the Commissioner (now OVIC). The
    # Bill's explanatory memorandum explains this at clause 10.
    # https://www.austlii.edu.au/cgi-bin/viewdoc/au/legis/vic/num_act/foiaoica20126o2012689/s16.html
    # https://content.legislation.vic.gov.au/sites/default/files/fdc08168-154c-302b-a27d-9298fc3c385c_571048exi1.pdf#page=6
    # ACT: FOI Act 2016 s 73, applicants go straight to the Ombudsman.
    # https://www.austlii.edu.au/cgi-bin/viewdb/au/legis/act/consol_act/foia2016222/
    #
    # Elsewhere, only some decisions skip internal review (for example, those
    # made by a Minister or agency head), which the jurisdiction can't tell us
    # on its own.
    def no_internal_review?
      %i[act vic].include?(jurisdiction) || has_tag?('no_internal_review')
    end

    def info_requests_hidden_count
      info_requests.where('prominence != ?', 'normal').count
    end
  end

  PublicBody.class_eval do
    def legislation
      case jurisdiction
      when :nsw
        Legislation.find!('gipa')
      when :qld, :tas
        Legislation.find!('rti')
      else
        Legislation.find!('foi')
      end
    end
  end

  InfoRequest.class_eval do
    # Make the due date stored by the host's set_due_dates jurisdiction-aware.
    # The host's version uses the site-wide reply_late_after_days config; ours
    # comes from the public body's jurisdiction tag (see PublicBody patches
    # above). The host calls this whenever an event resets due dates, and
    # stores the result in the date_response_required_by column.
    def calculate_date_response_required_by
      Holiday.due_date_from(date_initial_request_last_sent_at, public_body.reply_late_after_days,
                            public_body.working_or_calendar_days)
    end

    # Prefer the stored column, computing only as a fallback, exactly like the
    # host's own reader. From 2015 to 2026 this theme overrode the reader to
    # always recompute (the column didn't exist when the override was written),
    # which made InfoRequest#calculate_status - and any page rendering it, like
    # /list - slow enough that the status had to be hidden. Stored values are
    # kept jurisdiction-correct by the calculate_date_response_required_by
    # override; script/populate_due_dates.rb backfills requests stored before
    # that override existed (re-run it if a body changes jurisdiction tag).
    def date_response_required_by
      date = read_attribute(:date_response_required_by)
      return date if date

      calculate_date_response_required_by
    end
  end
end
