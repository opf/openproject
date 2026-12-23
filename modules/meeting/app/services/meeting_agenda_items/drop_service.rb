# frozen_string_literal: true

#-- copyright
# OpenProject is an open source project management software.
# Copyright (C) the OpenProject GmbH
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License version 3.
#
# OpenProject is a fork of ChiliProject, which is a fork of Redmine. The copyright follows:
# Copyright (C) 2006-2013 Jean-Philippe Lang
# Copyright (C) 2010-2013 the ChiliProject Team
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License
# as published by the Free Software Foundation; either version 2
# of the License, or (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program. If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module MeetingAgendaItems
  class DropService < ::BaseServices::BaseCallable
    include JournalizeWorkPackageActivity
    include Concerns::CopyAttachments

    attr_reader :user

    def initialize(user:, meeting_agenda_item:, page_meeting:)
      super()
      @user = user
      @meeting_agenda_item = meeting_agenda_item
      @page_meeting = page_meeting
      @old_section = meeting_agenda_item.meeting_section
    end

    def perform
      service_call = validate_drop
      return service_call if service_call.failure?

      service_call = perform_drop
      return service_call if service_call.failure?

      copy_attachments_from_meeting(@meeting_agenda_item, @old_section.meeting_id)
      journalize_move_on_work_package
      journalize_meetings

      service_call
    end

    private

    def validate_drop
      refusal = refusal_message
      refusal ? failure(refusal) : ServiceResult.success
    end

    def refusal_message
      return :error_unauthorized unless @user.allowed_in_project?(:manage_agendas, @page_meeting.project)
      return I18n.t(:error_invalid_list_move_anchor) unless target_section && valid_anchor?
      return I18n.t(:text_agenda_item_not_editable_anymore) unless editable?

      I18n.t("meeting.agenda_sorting.manual_order_disabled") if reorders_vote_sorted_item?
    end

    def editable?
      @meeting_agenda_item.editable? && target_section.editable?
    end

    def reorders_vote_sorted_item?
      @meeting_agenda_item.vote_based_ordering? && !section_changed?
    end

    def perform_drop
      refusal = nil
      MeetingSection.transaction do
        refusal = move_under_lock
        raise ActiveRecord::Rollback if refusal
      end
      return failure(refusal) if refusal

      ServiceResult.success(result: { section_changed: section_changed?,
                                      current_section: target_section,
                                      old_section: @old_section })
    rescue ActiveRecord::RecordInvalid => e
      ServiceResult.failure(result: @meeting_agenda_item, errors: e.record.errors)
    rescue ActiveRecord::RecordNotFound
      failure(I18n.t(:error_agenda_item_not_found))
    end

    def move_under_lock
      return I18n.t(:error_invalid_list_move_anchor) unless lock_sections
      return I18n.t(:error_agenda_item_moved) unless item_still_in_old_section?

      move_to_target_section if section_changed?
      I18n.t(:error_invalid_list_move_anchor) unless move_after_anchor
    end

    # A concurrent move may have deleted a default section or moved the item
    # between validation and the lock.
    # Moving the last item out of a default section destroys it, which shifts the
    # positions of its meeting's other sections, so those are locked up front too.
    def lock_sections
      ids = [@old_section.id, target_section.id].uniq
      locked_ids = MeetingSection
        .where(id: ids)
        .or(MeetingSection.where(meeting_id: @old_section.meeting_id, backlog: false))
        .lock_in_id_order
        .ids
      ids.all? { |id| locked_ids.include?(id) }
    end

    def item_still_in_old_section?
      @meeting_agenda_item.lock!.meeting_section_id == @old_section.id
    end

    def move_to_target_section
      @meeting_agenda_item.meeting_section = target_section
      raise ActiveRecord::RecordInvalid, @meeting_agenda_item unless UpdateContract.new(@meeting_agenda_item, user).validate

      @meeting_agenda_item.save!
    end

    def move_after_anchor
      return true if @meeting_agenda_item.vote_based_ordering?
      return append_to_target_section if params[:append]

      @meeting_agenda_item.move_after_anchor(params[:prev_id], scope: target_section.agenda_items)
    end

    def append_to_target_section
      @meeting_agenda_item.move_to_bottom
      @meeting_agenda_item.errors.none? || raise(ActiveRecord::RecordInvalid, @meeting_agenda_item)
    end

    def valid_anchor?
      return true if params[:append]

      prev_id = params[:prev_id]
      return true if prev_id.nil? || prev_id == ""

      anchor_id = Lists::MoveAfterAnchor.canonical_id(prev_id)
      anchor_id.present? &&
        anchor_id != @meeting_agenda_item.id &&
        target_section.agenda_items.exists?(id: anchor_id)
    end

    def section_changed?
      target_section.id != @old_section.id
    end

    def target_section
      return @target_section if defined?(@target_section)

      id = Lists::MoveAfterAnchor.canonical_id(params[:list_id])
      @target_section = id && (@page_meeting.sections.find_by(id:) || backlog_with_id(id))
    end

    def backlog_with_id(id)
      backlog = @page_meeting.backlog
      backlog if backlog&.id == id
    end

    def journalize_meetings
      [@old_section.meeting, @meeting_agenda_item.meeting].uniq.each(&:save_journals)
    end

    def journalize_move_on_work_package
      return if @old_section.meeting_id == @meeting_agenda_item.meeting_id

      destination = @meeting_agenda_item.meeting
      source_meeting = @old_section.meeting if destination.series_template?

      journalize_agenda_item(@meeting_agenda_item,
                             Journal::CausedByMeetingAgendaItemMoved.new(destination, source_meeting:))
    end

    def failure(message)
      ServiceResult.failure(result: @meeting_agenda_item).tap do |call|
        call.errors.add(:base, message)
      end
    end
  end
end
