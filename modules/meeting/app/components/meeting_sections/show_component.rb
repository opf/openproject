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
  class ShowComponent < ApplicationComponent
    include ApplicationHelper
    include OpPrimer::ComponentHelpers
    include OpTurbo::Streamable

    with_collection_parameter :meeting_section

    def initialize(meeting_section:, form_hidden: true, form_type: :simple, insert_target_modified: true,
                   force_wrapper: false, state: :show, collapsed: nil, current_occurrence: nil,
                   multiple_sections: nil)
      super

      @meeting = meeting_section.meeting
      @meeting_section = meeting_section
      @meeting_agenda_items = meeting_section.ordered_agenda_items.includes(:emoji_reactions)
      @form_hidden = form_hidden
      @form_type = form_type
      @insert_target_modified = insert_target_modified
      @force_wrapper = force_wrapper
      @state = state
      @collapsed = collapsed
      @current_occurrence = current_occurrence
      @multiple_sections = multiple_sections
    end

    private

    def wrapper_uniq_by
      @meeting_section.id
    end

    def insert_target_modified?
      @insert_target_modified
    end

    def insert_target_modifier_id
      "meeting-agenda-items-new-item-#{@meeting_section.id}"
    end

    def editable?
      @meeting_section.agenda_editable?
    end

    def render_section_wrapper?
      return false if render_backlog?

      @force_wrapper || !@meeting_section.untitled? || multiple_sections?
    end

    def multiple_sections?
      @multiple_sections = @meeting.sections.many? if @multiple_sections.nil?
      @multiple_sections
    end

    def render_new_button_in_section?
      @meeting_agenda_items.empty? && @form_hidden && editable?
    end

    def wrapper_data_attributes
      { test_selector: "meeting-section-container-#{@meeting_section.id}" }.merge(section_item_data)
    end

    def section_item_data
      return {} if render_backlog? || !editable?

      {
        controller: "sortable-lists--item",
        sortable_lists__item_id_value: @meeting_section.id,
        sortable_lists__item_type_value: MeetingSection::SORTABLE_LIST_TYPE,
        sortable_lists__item_label_value: @meeting_section.display_title,
        sortable_lists__item_labelledby_value: MeetingSections::HeaderComponent.title_id(@meeting_section),
        sortable_lists__item_mobility_value: ("fixed" unless render_section_wrapper?)
      }.compact
    end

    def box_data
      return agenda_items_list_data if section_item_data.empty?

      agenda_items_list_data.merge(sortable_lists__item_target: "preview")
    end

    # Vote-sorted sections accept drops, but place the item by its votes, so
    # the client's placement and announcement can disagree until the morph
    # (https://community.openproject.org/wp/DREAM-884).
    def agenda_items_list_data
      return {} unless editable?

      {
        controller: "sortable-lists--list",
        sortable_lists__list_type_value: MeetingAgendaItem::SORTABLE_LIST_TYPE,
        sortable_lists__list_accepted_type_value: MeetingAgendaItem::SORTABLE_LIST_TYPE,
        sortable_lists__list_id_value: @meeting_section.id,
        sortable_lists__list_name_value: @meeting_section.display_title,
        sortable_lists__list_labelledby_value: MeetingSections::HeaderComponent.title_id(@meeting_section)
      }
    end

    def render_backlog?
      @meeting_section == @meeting.backlog
    end
  end
end
