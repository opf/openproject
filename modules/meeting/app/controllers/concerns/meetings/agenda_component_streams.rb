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
  module AgendaComponentStreams
    extend ActiveSupport::Concern

    included do
      helper_method :sorted_agenda_item_ids

      def sorted_agenda_item_ids(meeting = @meeting)
        meeting.ordered_agenda_items.map(&:id)
      end

      def replace_presentation_show_via_turbo_stream(current_id:)
        replace_via_turbo_stream(
          component: Meetings::PresentationMode::ShowComponent.new(
            meeting: @meeting,
            sorted_agenda_item_ids:,
            current_id:,
            started_at: @started_at
          )
        )
      end

      def update_header_component_via_turbo_stream(meeting: @meeting, state: :show)
        update_via_turbo_stream(
          component: Meetings::HeaderComponent.new(
            meeting:,
            state:
          )
        )
      end

      def update_sidebar_component_via_turbo_stream(meeting: @meeting)
        update_via_turbo_stream(
          component: Meetings::SidePanelComponent.new(
            meeting:
          )
        )
      end

      def update_sidebar_details_component_via_turbo_stream(meeting: @meeting)
        return if meeting.onetime_template?

        update_via_turbo_stream(
          component: Meetings::SidePanel::DetailsComponent.new(
            meeting:
          )
        )
      end

      def update_sidebar_state_component_via_turbo_stream(meeting: @meeting)
        return if meeting.onetime_template?

        update_via_turbo_stream(
          component: Meetings::SidePanel::StateComponent.new(
            meeting:
          )
        )
      end

      def update_sidebar_details_form_component_via_turbo_stream(meeting: @meeting, status: :bad_request)
        update_via_turbo_stream(
          component: Meetings::SidePanel::DetailsFormComponent.new(
            meeting:
          ),
          status:
        )
      end

      def update_sidebar_participants_component_via_turbo_stream(meeting: @meeting)
        return if meeting.onetime_template?

        update_via_turbo_stream(
          component: Meetings::SidePanel::ParticipantsComponent.new(
            meeting:
          )
        )
      end

      def update_sidebar_sharing_component_via_turbo_stream(meeting: @meeting)
        return unless meeting.onetime_template?

        update_via_turbo_stream(
          component: Meetings::SidePanel::SharingComponent.new(
            meeting:
          )
        )
      end

      def update_add_user_form_component_via_turbo_stream(meeting: @meeting)
        update_via_turbo_stream(
          component: Meetings::Participants::AddUserFormComponent.new(meeting:)
        )
      end

      def update_list_component_via_turbo_stream(meeting: @meeting)
        update_via_turbo_stream(
          component: Meetings::Participants::ListComponent.new(meeting:)
        )
      end

      def update_box_row_component_via_turbo_stream(participant:, meeting: @meeting)
        update_via_turbo_stream(
          component: Meetings::Participants::BoxRowComponent.new(meeting:, participant:)
        )
      end

      def update_show_items_via_turbo_stream(meeting: @meeting, current_occurrence: nil)
        meeting.sections.each do |meeting_section|
          update_show_items_of_section_via_turbo_stream(meeting_section:, current_occurrence:)
        end
      end

      def update_show_items_of_section_via_turbo_stream(current_occurrence:, meeting_section: @meeting_section)
        agenda_items = meeting_section.ordered_agenda_items.with_includes_to_render
        first_and_last = [agenda_items.first, agenda_items.last]

        agenda_items.each do |meeting_agenda_item|
          update_via_turbo_stream(
            component: MeetingAgendaItems::ItemComponent::ShowComponent.new(meeting_agenda_item:, first_and_last:,
                                                                            current_occurrence:)
          )
        end
      end

      def update_new_component_via_turbo_stream(hidden: false, meeting_section: @meeting_section,
                                                meeting_agenda_item: nil, meeting: @meeting, type: :simple,
                                                current_occurrence: nil)
        if meeting_section.nil? && meeting_agenda_item.nil?
          meeting_section = meeting.sections.last
        end

        if meeting_agenda_item.present?
          meeting_section = meeting_agenda_item.meeting_section
        end

        update_via_turbo_stream(
          component: MeetingAgendaItems::NewComponent.new(
            hidden:,
            meeting:,
            meeting_section:,
            meeting_agenda_item:,
            type:,
            current_occurrence:
          )
        )
      end

      def update_new_button_via_turbo_stream(disabled: false, meeting: @meeting, meeting_section: nil)
        return unless User.current.allowed_in_project?(:manage_agendas, @meeting.project)

        update_via_turbo_stream(
          component: MeetingAgendaItems::NewButtonComponent.new(
            disabled:,
            meeting:,
            meeting_section:
          )
        )
      end

      def render_agenda_item_form_via_turbo_stream(collapsed:, current_occurrence:, meeting: @meeting,
                                                   meeting_section: @meeting_section, type: :simple)
        # Nil case is for onetime templates
        if meeting.sections.empty? && (meeting_section.nil? || meeting_section != meeting.backlog)
          render_agenda_item_form_for_empty_meeting_via_turbo_stream(type:)
        else
          render_agenda_item_form_in_section_via_turbo_stream(meeting:, meeting_section:, type:, collapsed:, current_occurrence:)
        end

        update_new_button_via_turbo_stream(disabled: true) unless meeting_section == meeting.backlog
      end

      def render_relative_agenda_item_form_via_turbo_stream(relative_to:, insert_position:, current_occurrence:,
                                                            type: :simple)
        remove_relative_agenda_item_form_via_turbo_stream(relative_to:, insert_position:)

        new_component = MeetingAgendaItems::NewComponent.new(
          meeting: relative_to.meeting,
          meeting_section: relative_to.meeting_section,
          hidden: false,
          type:,
          current_occurrence:,
          relative_to:,
          insert_position:
        )
        target_component = MeetingAgendaItems::ItemComponent.new(
          meeting_agenda_item: relative_to,
          current_occurrence:
        )

        if insert_position == "above"
          add_before_via_turbo_stream(component: new_component, target_component:)
        else
          add_after_via_turbo_stream(component: new_component, target_component:)
        end
      end

      def add_relative_item_via_turbo_stream(relative_to:, insert_position:, current_occurrence:,
                                             meeting_agenda_item: @meeting_agenda_item)
        remove_relative_agenda_item_form_via_turbo_stream(relative_to:, insert_position:)

        item_component = MeetingAgendaItems::ItemComponent.new(
          state: :show,
          meeting_agenda_item:,
          current_occurrence:
        )
        target_component = MeetingAgendaItems::ItemComponent.new(
          meeting_agenda_item: relative_to,
          current_occurrence:
        )

        if insert_position == "above"
          add_before_via_turbo_stream(component: item_component, target_component:)
        else
          add_after_via_turbo_stream(component: item_component, target_component:)
        end

        update_show_items_via_turbo_stream(current_occurrence:)
      end

      def update_relative_agenda_item_form_via_turbo_stream(relative_to:, insert_position:, meeting_agenda_item:,
                                                            type: :simple, current_occurrence: nil)
        update_via_turbo_stream(
          component: MeetingAgendaItems::NewComponent.new(
            meeting: relative_to.meeting,
            meeting_section: relative_to.meeting_section,
            meeting_agenda_item:,
            hidden: false,
            type:,
            current_occurrence:,
            relative_to:,
            insert_position:
          )
        )
      end

      def remove_relative_agenda_item_form_via_turbo_stream(relative_to:, insert_position:)
        remove_via_turbo_stream(
          component: MeetingAgendaItems::NewComponent.new(
            meeting: relative_to.meeting,
            meeting_section: relative_to.meeting_section,
            relative_to:,
            insert_position:
          )
        )
      end

      def render_agenda_item_form_for_empty_meeting_via_turbo_stream(type: :simple)
        update_new_component_via_turbo_stream(
          hidden: false,
          meeting_section: nil,
          type:
        )
      end

      def render_agenda_item_form_in_section_via_turbo_stream(collapsed:, current_occurrence:, meeting: @meeting,
                                                              meeting_section: @meeting_section, type: :simple)
        if meeting_section.nil?
          meeting_section = meeting.sections.last
        end
        if meeting_section.agenda_items.empty?
          update_section_via_turbo_stream(meeting_section:, form_hidden: false, form_type: type, collapsed:, current_occurrence:)
        else
          update_new_component_via_turbo_stream(
            hidden: false,
            meeting_section:,
            type:,
            current_occurrence:
          )
        end
      end

      def update_list_via_turbo_stream(meeting: @meeting, form_hidden: true, form_type: :simple)
        update_via_turbo_stream(
          component: MeetingAgendaItems::ListComponent.new(
            meeting:,
            form_hidden:,
            form_type:
          )
        )
        # as the list is updated without displaying the form, the new button needs to be enabled again
        # the new button might be in a disabled state
        update_new_button_via_turbo_stream(disabled: false, meeting:) if form_hidden == true
      end

      def replace_item_via_turbo_stream(current_occurrence:,
                                        state: :show,
                                        meeting_agenda_item: @meeting_agenda_item,
                                        presentation_mode: false,
                                        **)
        replace_via_turbo_stream(
          component: MeetingAgendaItems::ItemComponent.new(
            state:,
            meeting_agenda_item:,
            current_occurrence:,
            presentation_mode:,
            **
          )
        )
        update_show_items_via_turbo_stream(current_occurrence:) unless presentation_mode
      end

      def add_item_via_turbo_stream(current_occurrence:, meeting_agenda_item: @meeting_agenda_item, clear_slate: false) # rubocop:disable Metrics/AbcSize
        if meeting_agenda_item.vote_based_ordering?
          update_list_via_turbo_stream
          return
        end

        if clear_slate
          update_list_via_turbo_stream(form_hidden: false, form_type: @agenda_item_type)
        elsif meeting_agenda_item.meeting.agenda_items.one? && meeting_agenda_item.meeting.sections.present?
          update_list_via_turbo_stream(form_hidden: true)

          update_new_component_via_turbo_stream(
            hidden: true,
            meeting_section: meeting_agenda_item.meeting_section,
            type: @agenda_item_type,
            current_occurrence:
          )
        else
          update_section_header_via_turbo_stream(meeting_section: meeting_agenda_item.meeting_section)

          add_before_via_turbo_stream(
            component: MeetingAgendaItems::ItemComponent.new(
              state: :show,
              meeting_agenda_item:,
              current_occurrence:
            ),
            target_component: MeetingSections::ShowComponent.new(
              meeting_section: @meeting_agenda_item.meeting_section
            )
          )

          update_new_component_via_turbo_stream(
            hidden: true,
            meeting_section: meeting_agenda_item.meeting_section,
            type: @agenda_item_type,
            current_occurrence:
          )

          update_new_button_via_turbo_stream(disabled: false)

          update_show_items_via_turbo_stream
        end
      end

      def remove_item_via_turbo_stream(meeting_agenda_item: @meeting_agenda_item, clear_slate: false, current_occurrence: nil)
        if clear_slate
          update_list_via_turbo_stream
        else
          update_show_items_of_section_via_turbo_stream(meeting_section: meeting_agenda_item.meeting_section, current_occurrence:)
          if meeting_agenda_item.meeting_section.agenda_items.empty?
            # Show the empty section state by updating the whole section if items are empty
            update_section_via_turbo_stream(meeting_section: meeting_agenda_item.meeting_section, current_occurrence:)
          else
            remove_via_turbo_stream(
              component: MeetingAgendaItems::ItemComponent.new(
                state: :show,
                meeting_agenda_item:,
                display_notes_input: nil,
                current_occurrence:
              )
            )
          end
        end
      end

      def render_base_error_in_flash_message_via_turbo_stream(errors)
        if errors[:base].present?
          render_error_flash_message_via_turbo_stream(message: errors[:base].to_sentence)
        end
      end

      def update_section_headers_via_turbo_stream(meeting: @meeting)
        meeting.sections.each do |meeting_section|
          update_section_header_via_turbo_stream(meeting_section:)
        end
      end

      def update_section_header_via_turbo_stream(meeting_section: @meeting_section, state: :show)
        return if meeting_section.backlog?

        update_via_turbo_stream(
          component: MeetingSections::HeaderComponent.new(
            meeting_section:,
            state:
          )
        )
      end

      def update_backlog_via_turbo_stream(collapsed:, meeting: @meeting)
        update_via_turbo_stream(
          component: MeetingSections::Backlogs::ContainerComponent.new(
            meeting: meeting,
            collapsed:
          )
        )
      end

      def update_outcomes_via_turbo_stream(meeting_agenda_item: @meeting_agenda_item)
        update_via_turbo_stream(
          component: MeetingAgendaItems::Outcomes::WrapperComponent.new(
            meeting_agenda_item:
          )
        )
      end

      def update_section_via_turbo_stream(meeting_section: @meeting_section, form_hidden: true, form_type: :simple,
                                          force_wrapper: false, state: :show, collapsed: nil, current_occurrence: nil)
        update_via_turbo_stream(
          component: MeetingSections::ShowComponent.new(
            meeting_section:,
            form_type:,
            form_hidden:,
            force_wrapper:,
            state:,
            collapsed:,
            current_occurrence:
          )
        )
      end

      def add_section_via_turbo_stream(meeting_section: @meeting_section)
        if meeting_section.meeting.sections.count <= 2
          # hide blank slate again through rerendering the list component -> count == 0
          # or show section wrapper of first untitled section -> count == 1
          update_list_via_turbo_stream
          # CODE MAINTENANCE: potentially loosing edit state in last section
        else
          append_via_turbo_stream(
            component: MeetingSections::ShowComponent.new(
              meeting_section:
            ),
            target_component: MeetingAgendaItems::ListComponent.new(
              meeting: meeting_section.meeting
            )
          )
        end
      end

      def remove_section_via_turbo_stream(meeting_section: @meeting_section)
        if meeting_section.meeting.sections.count <= 1
          # show blank slate again through rerendering the list component -> count == 0
          # or hide section wrapper of first (potentially) untitled section -> count == 1
          update_list_via_turbo_stream
          # CODE MAINTENANCE: potentially loosing edit state in last section
        else
          remove_via_turbo_stream(
            component: MeetingSections::ShowComponent.new(
              meeting_section:
            )
          )
        end
      end

      def update_meeting_metadata_via_turbo_stream
        update_header_component_via_turbo_stream
        update_sidebar_component_via_turbo_stream
      end

      def update_all_via_turbo_stream
        update_header_component_via_turbo_stream
        update_sidebar_component_via_turbo_stream
        update_new_button_via_turbo_stream
        update_list_via_turbo_stream
      end

      def update_agenda_after_section_move_via_turbo_stream(meeting: @meeting)
        morph_list_via_turbo_stream(meeting:)
        update_header_component_via_turbo_stream(meeting:)
        update_sidebar_details_component_via_turbo_stream(meeting:)
      end

      def update_agenda_after_move_via_turbo_stream(meeting: @meeting)
        update_agenda_after_section_move_via_turbo_stream(meeting:)
        morph_backlog_via_turbo_stream(meeting:)
      end

      def respond_with_refused_move(message, meeting: @meeting, backlog: true)
        render_error_flash_message_via_turbo_stream(message:)
        if backlog
          update_agenda_after_move_via_turbo_stream(meeting:)
        else
          update_agenda_after_section_move_via_turbo_stream(meeting:)
        end
        update_sidebar_state_component_via_turbo_stream(meeting:)
        # Not for an open meeting: the button would render enabled even under an open new-item form.
        update_new_button_via_turbo_stream(meeting:) if meeting.closed?
        respond_with_turbo_streams(status: :unprocessable_content)
      end

      def morph_list_via_turbo_stream(meeting: @meeting)
        update_via_turbo_stream(component: MeetingAgendaItems::ListComponent.new(meeting:), method: :morph)
      end

      def morph_backlog_via_turbo_stream(meeting: @meeting)
        update_via_turbo_stream(
          component: MeetingSections::Backlogs::ContainerComponent.new(meeting:, collapsed: nil),
          method: :morph
        )
      end
    end
  end
end
