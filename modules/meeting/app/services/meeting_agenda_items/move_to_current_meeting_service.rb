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
  class MoveToCurrentMeetingService < ::BaseServices::BaseCallable
    include JournalizeWorkPackageActivity
    include Concerns::CopyAttachments

    attr_reader :user

    def initialize(user:, meeting_agenda_item:, meeting:)
      super()
      @user = user
      @meeting_agenda_item = meeting_agenda_item
      @meeting = meeting
      @backlog = meeting_agenda_item.meeting_section
    end

    def perform
      outcome = refusal_message || move_under_lock
      return failure(outcome || I18n.t(:notice_locking_conflict)) unless outcome == :moved

      copy_attachments_from_meeting(@meeting_agenda_item, @backlog.meeting_id)
      journalize
      ServiceResult.success(result: @meeting_agenda_item)
    rescue ActiveRecord::RecordInvalid => e
      ServiceResult.failure(result: @meeting_agenda_item, errors: e.record.errors)
    rescue ActiveRecord::RecordNotFound
      failure(I18n.t(:error_agenda_item_not_found))
    end

    private

    def refusal_message
      return :error_unauthorized unless @user.allowed_in_project?(:manage_agendas, @meeting.project)
      return I18n.t(:text_agenda_item_not_in_backlog) unless @backlog == @meeting.backlog

      I18n.t(:text_agenda_item_not_editable_anymore) unless @meeting_agenda_item.editable? && !@meeting.closed?
    end

    # Serializes concurrent moves into a meeting without sections, so they share one default section.
    # The last section is only resolved under the lock, as a concurrent change may delete or add one.
    # See https://community.openproject.org/wp/OP-21005
    def move_under_lock
      OpenProject::Mutex.with_advisory_lock_transaction(@meeting, "sections", blocking: true) do
        sections = lock_sections
        next I18n.t(:error_agenda_item_moved) unless item_still_in_backlog?

        append_to(sections.max_by(&:position) || @meeting.sections.create!(title: ""))
        :moved
      end
    end

    # The backlog is locked as well, as moving the item out of it shifts the positions of its other items.
    # See https://community.openproject.org/wp/OP-21005
    def lock_sections
      MeetingSection
        .where(id: @backlog.id)
        .or(MeetingSection.where(meeting_id: @meeting.id, backlog: false))
        .lock_in_id_order
        .reject(&:backlog?)
    end

    def item_still_in_backlog?
      @meeting_agenda_item.lock!.meeting_section_id == @backlog.id
    end

    def append_to(section)
      @meeting_agenda_item.remove_from_list
      @meeting_agenda_item.update!(meeting_section: section)
    end

    def journalize
      source_meeting = @backlog.meeting

      if source_meeting != @meeting
        journalize_agenda_item(@meeting_agenda_item, Journal::CausedByMeetingAgendaItemMoved.new(@meeting))
      end

      [source_meeting, @meeting].uniq.each(&:save_journals)
    end

    def failure(message)
      ServiceResult.failure(result: @meeting_agenda_item).tap do |call|
        call.errors.add(:base, message)
      end
    end
  end
end
