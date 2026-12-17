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

module MeetingSections
  class HeaderComponent < ApplicationComponent
    include ApplicationHelper
    include OpPrimer::ComponentHelpers
    include OpTurbo::Streamable
    include SortableLists::MoveMenu

    def self.title_id(meeting_section)
      "meeting-section-title-#{meeting_section.id}"
    end

    def initialize(meeting_section:, state: :show, multiple_sections: nil)
      super

      @meeting_section = meeting_section
      @meeting_agenda_items = meeting_section.agenda_items
      @state = state
      @multiple_sections = multiple_sections
    end

    private

    def wrapper_uniq_by
      @meeting_section.id
    end

    def wrapper_data_attributes
      {
        test_selector: "meeting-section-header-container-#{@meeting_section.id}"
      }
    end

    def editable?
      @meeting_section.agenda_editable?
    end

    def movable?
      @multiple_sections = @meeting_section.meeting.sections.many? if @multiple_sections.nil?
      @multiple_sections
    end

    def drag_handle
      render(
        Primer::OpenProject::DragHandle.new(
          classes: "handle",
          data: { sortable_lists__item_target: "handle", test_selector: "meeting-section-drag-handle" }
        )
      )
    end

    def edit_form_data
      {
        controller: "meetings--section-form scroll-into-view",
        "meetings--section-form-cancel-url-value": cancel_edit_project_meeting_section_path(
          @meeting_section.meeting.project,
          @meeting_section.meeting,
          @meeting_section
        )
      }
    end

    def edit_action_item(menu)
      return unless editable?

      menu.with_item(label: t("label_section_rename"),
                     href: edit_project_meeting_section_path(@meeting_section.meeting.project,
                                                             @meeting_section.meeting,
                                                             @meeting_section),
                     content_arguments: {
                       data: { "turbo-stream": true, "test-selector": "meeting-section-edit" }
                     }) do |item|
        item.with_leading_visual_icon(icon: :pencil)
      end
    end

    def copy_action_item(menu)
      url = project_meeting_url(@meeting_section.meeting.project,
                                @meeting_section.meeting,
                                anchor: MeetingSections::ShowComponent.component_id(@meeting_section))
      menu.with_item(label: t("meeting.copy.to_clipboard"),
                     tag: :"clipboard-copy",
                     content_arguments: { value: url }) do |item|
        item.with_leading_visual_icon(icon: :paste)
      end
    end

    def add_agenda_item_action(menu)
      menu.with_item(
        label: t("label_agenda_item_add"),
        href: new_project_meeting_agenda_item_path(@meeting_section.meeting.project,
                                                   @meeting_section.meeting,
                                                   type: "simple",
                                                   meeting_section_id: @meeting_section&.id),
        content_arguments: {
          data: { "turbo-stream": true, "test-selector": "meeting-section-add-agenda-item-from-menu" }
        }
      ) do |item|
        item.with_leading_visual_icon(icon: :plus)
      end
    end

    def add_work_package_action(menu)
      menu.with_item(
        label: t("label_agenda_item_work_package_add"),
        href: new_project_meeting_agenda_item_path(@meeting_section.meeting.project,
                                                   @meeting_section.meeting,
                                                   type: "work_package",
                                                   meeting_section_id: @meeting_section&.id),
        content_arguments: {
          data: { "turbo-stream": true, "test-selector": "meeting-section-add-work-package-from-menu" }
        }
      ) do |item|
        item.with_leading_visual_icon(icon: :plus)
      end
    end

    def delete_action_item(menu)
      confirm_text =
        if @meeting_section.agenda_items.any?
          t("meeting_section.delete_confirmation")
        else
          t("text_are_you_sure")
        end
      menu.with_item(label: t("text_destroy"),
                     tag: :button,
                     scheme: :danger,
                     content_arguments: { data: {
                       action: "click->meetings--submit#intercept",
                       href: project_meeting_section_path(@meeting_section.meeting.project,
                                                          @meeting_section.meeting,
                                                          @meeting_section),
                       method: "DELETE",
                       confirm_message: confirm_text,
                       test_selector: "meeting-section-delete"
                     } }) do |item|
        item.with_leading_visual_icon(icon: :trash)
      end
    end
  end
end
