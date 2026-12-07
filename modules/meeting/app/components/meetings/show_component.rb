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

module Meetings
  class ShowComponent < ApplicationComponent
    include ApplicationHelper
    include OpPrimer::ComponentHelpers

    AGENDA_ID = "meetings-show-component-agenda"
    AGENDA_RECONCILED_EVENT = "op-dispatched:meetings:agenda-reconciled"

    def initialize(meeting:, state: :show)
      super

      @meeting = meeting
      @project = meeting.project
      @state = state
    end

    private

    def show_page_data_attributes
      {
        turbo: true,
        controller: "meetings--submit"
      }
    end

    def agenda_data_attributes
      {
        controller: "sortable-lists meetings--agenda",
        action: "sortable-lists:before-move->meetings--agenda#confirmMove " \
                "turbo:before-morph-element->meetings--agenda#beforeMorph " \
                "turbo:before-morph-attribute->meetings--agenda#keepMenuReady " \
                "turbo:morph-element->meetings--agenda#afterMorph " \
                "#{AGENDA_RECONCILED_EVENT}@document->meetings--agenda#resetAfterReconcile",
        sortable_lists_move_url_templates_value: move_url_templates.to_json,
        sortable_lists_sortable_lists__list_outlet: "##{AGENDA_ID} [data-controller~='sortable-lists--list']",
        sortable_lists_sortable_lists__item_outlet: "##{AGENDA_ID} [data-controller~='sortable-lists--item']"
      }
    end

    def move_url_templates
      id_placeholder = "__id__"
      {
        MeetingSection::SORTABLE_LIST_TYPE =>
          drop_project_meeting_section_path(@project, @meeting, id_placeholder).sub(id_placeholder, "{id}"),
        MeetingAgendaItem::SORTABLE_LIST_TYPE =>
          drop_project_meeting_agenda_item_path(@project, @meeting, id_placeholder).sub(id_placeholder, "{id}")
      }
    end
  end
end
