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
  class ItemComponent::EditComponent < ApplicationComponent
    include ApplicationHelper
    include OpPrimer::ComponentHelpers
    include MeetingAgendaItems::SortableItem

    def initialize(meeting_agenda_item:,
                   display_notes_input: nil,
                   current_occurrence: nil,
                   presentation_mode: false,
                   slide: nil)
      super

      @meeting_agenda_item = meeting_agenda_item
      @type = @meeting_agenda_item.item_type.to_sym
      @display_notes_input = display_notes_input
      @current_occurrence = current_occurrence
      @presentation_mode = presentation_mode
      @slide = slide
    end

    def call
      render(Primer::Box.new(pl: 3, data: sortable_item_data(mobility: "fixed"))) do
        render(
          MeetingAgendaItems::FormComponent.new(
            meeting: @meeting_agenda_item.meeting,
            meeting_section: @meeting_agenda_item.meeting_section,
            meeting_agenda_item: @meeting_agenda_item,
            method: :put,
            submit_path: project_meeting_agenda_item_path(
              @meeting_agenda_item.meeting.project,
              @meeting_agenda_item.meeting,
              @meeting_agenda_item,
              format: :turbo_stream,
              current_occurrence: @current_occurrence,
              presentation_mode: @presentation_mode,
              slide: @slide
            ),
            cancel_path: cancel_edit_project_meeting_agenda_item_path(
              @meeting_agenda_item.meeting.project, @meeting_agenda_item.meeting, @meeting_agenda_item,
              current_occurrence: @current_occurrence,
              presentation_mode: @presentation_mode,
              slide: @slide
            ),
            type: @type,
            display_notes_input: @display_notes_input
          )
        )
      end
    end
  end
end
