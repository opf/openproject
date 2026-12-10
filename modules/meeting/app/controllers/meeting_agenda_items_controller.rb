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

class MeetingAgendaItemsController < ApplicationController
  include AttachableServiceCall
  include OpTurbo::ComponentStream
  include OpTurbo::FlashStreamHelper
  include Meetings::AgendaComponentStreams
  include Meetings::PresentationNavigation
  include SortableLists::DropRequestValidation

  configure_drop_request list_id_scoped: true, list_type: MeetingAgendaItem::SORTABLE_LIST_TYPE

  load_and_authorize_with_permission_in_project :manage_agendas
  authorize_with_permission :add_work_packages,
                            only: %i[convert_to_work_package_dialog
                                     convert_to_work_package
                                     refresh_convert_to_work_package_dialog]

  before_action :set_meeting
  before_action :set_agenda_item_type, only: %i[new create]
  before_action :set_presentation_mode,
                only: %i[new cancel_new edit cancel_edit create update destroy move_to_backlog move_to_section_dialog
                         convert_to_work_package move_to_next_meeting move_to_next_meeting_dialog]
  before_action :set_meeting_agenda_item,
                except: %i[new cancel_new create drop move_to_backlog move_to_current_meeting move_to_section]
  before_action :set_agenda_item_to_move, only: %i[drop move_to_backlog move_to_current_meeting]
  before_action :set_agenda_item_to_move_in_dialog, only: %i[move_to_section]
  before_action :set_current_occurrence,
                only: %i[new cancel_new edit cancel_edit create update destroy move_to_section_dialog
                         convert_to_work_package]
  before_action :check_recurring_meeting_param,
                only: %i[move_to_next_meeting move_to_next_meeting_dialog duplicate_in_next_meeting
                         duplicate_in_next_meeting_dialog]
  before_action :set_relative_insert, only: %i[new create cancel_new]

  def new
    if @meeting.closed?
      update_all_via_turbo_stream
      render_error_flash_message_via_turbo_stream(message: t("text_meeting_not_editable_anymore"))
    elsif @relative_to.present?
      render_relative_agenda_item_form_via_turbo_stream(
        relative_to: @relative_to,
        insert_position: @insert_position,
        type: @agenda_item_type,
        current_occurrence: @current_occurrence
      )
    else
      if params[:meeting_section_id].present?
        meeting_section = find_meeting_section
        if meeting_section.backlog?
          collapsed = false
        end
      end
      render_agenda_item_form_via_turbo_stream(meeting_section:, collapsed:, type: @agenda_item_type,
                                               current_occurrence: @current_occurrence)
    end

    respond_with_turbo_streams
  end

  def cancel_new
    if @relative_to.present?
      remove_relative_agenda_item_form_via_turbo_stream(relative_to: @relative_to, insert_position: @insert_position)
    else
      cancel_new_in_section
    end

    respond_with_turbo_streams
  end

  def edit
    if @meeting_agenda_item.editable?
      replace_item_via_turbo_stream(state: :edit,
                                    display_notes_input: params[:display_notes_input],
                                    presentation_mode: @presentation_mode,
                                    slide: @slide,
                                    current_occurrence: @current_occurrence)
    else
      update_all_via_turbo_stream
      render_error_flash_message_via_turbo_stream(message: t("text_meeting_not_editable_anymore"))
    end

    respond_with_turbo_streams
  end

  def cancel_edit
    replace_item_via_turbo_stream(state: :show,
                                  current_occurrence: @current_occurrence,
                                  presentation_mode: @presentation_mode,
                                  slide: @slide)

    respond_with_turbo_streams
  end

  def create
    call = ::MeetingAgendaItems::CreateService
      .new(user: current_user)
      .call(
        meeting_agenda_item_params.merge(
          meeting_id: @meeting.id,
          item_type: @agenda_item_type.presence || MeetingAgendaItem::ITEM_TYPES[:simple]
        )
      )

    @meeting_agenda_item = call.result

    if call.success?
      handle_successful_create
    else
      handle_failed_create(call)
    end

    respond_with_turbo_streams
  end

  def update
    call = update_agenda_item(meeting_agenda_item_params)

    if call.success?
      unless @meeting_agenda_item.meeting_section.backlog?
        reset_meeting_from_agenda_item
        update_header_component_via_turbo_stream
        update_sidebar_details_component_via_turbo_stream
      end
      replace_item_via_turbo_stream(current_occurrence: @current_occurrence,
                                    presentation_mode: @presentation_mode,
                                    slide: @slide)
      update_section_header_via_turbo_stream(meeting_section: @meeting_agenda_item.meeting_section)
    else
      restore_stale_section
      # show errors
      replace_item_via_turbo_stream(state: :edit,
                                    current_occurrence: @current_occurrence,
                                    presentation_mode: @presentation_mode,
                                    slide: @slide)
      render_base_error_in_flash_message_via_turbo_stream(call.errors)
    end

    respond_with_turbo_streams
  end

  def destroy # rubocop:disable Metrics/AbcSize
    section = @meeting_agenda_item.meeting_section

    call = ::MeetingAgendaItems::DeleteService
      .new(user: current_user, model: @meeting_agenda_item)
      .call

    if call.success?
      if section.backlog?
        update_section_via_turbo_stream(meeting_section: section, collapsed: false, current_occurrence: @current_occurrence)
      else
        reset_meeting_from_agenda_item
        update_header_component_via_turbo_stream
        update_sidebar_details_component_via_turbo_stream
        remove_item_via_turbo_stream(clear_slate: @meeting.agenda_items.empty?, current_occurrence: @current_occurrence)

        # If section is deleted via an after_destroy/after_update action, it needs to be handled separately
        if MeetingSection.exists?(section.id) && section&.reload.present?
          update_section_header_via_turbo_stream(meeting_section: section)
        end
      end
    else
      generic_call_failure_response(call)
    end

    respond_with_turbo_streams
  end

  def drop
    return respond_with_refused_move(I18n.t(:error_invalid_list_move_anchor)) unless valid_drop_request?

    respond_to_agenda_move(drop_agenda_item(list_id: drop_params[:list_id], prev_id: drop_params[:prev_id]))
  end

  def move_to_backlog
    backlog = @meeting.backlog
    return refuse_move(I18n.t(:text_meeting_without_backlog)) if backlog.nil?
    return refuse_move(I18n.t(:text_agenda_item_already_in_backlog)) if @meeting_agenda_item.in_backlog?

    previous_index = presentation_previous_index
    call = append_agenda_item(backlog)

    if call.failure?
      refuse_move(call.message)
    elsif @presentation_mode
      advance_presentation_after_move(previous_index, t(:text_agenda_item_moved_to_backlog))
    else
      respond_to_agenda_move(call)
    end
  end

  def move_to_current_meeting
    return respond_with_refused_move(I18n.t(:text_agenda_item_not_in_backlog)) unless @meeting_agenda_item.in_backlog?

    section = @meeting.sections.last
    call = section ? append_agenda_item(section) : update_agenda_item(meeting: @meeting, meeting_section: nil)

    respond_to_agenda_move(call)
  end

  def move_to_next_meeting_dialog
    next_occurrence = resolve_next_meeting_occurrence
    return if next_occurrence.nil?

    respond_with_dialog MeetingAgendaItems::MoveToNextMeetingDialogComponent.new(
      agenda_item: @meeting_agenda_item,
      datetime: params[:datetime],
      skipped_cancelled: params[:skipped_cancelled],
      skipped_closed: params[:skipped_closed],
      next_occurrence:,
      presentation_mode: @presentation_mode,
      started_at: params[:started_at]
    )
  end

  def duplicate_in_next_meeting_dialog
    next_occurrence = resolve_next_meeting_occurrence
    return if next_occurrence.nil?

    respond_with_dialog MeetingAgendaItems::DuplicateInNextMeetingDialogComponent.new(
      agenda_item: @meeting_agenda_item,
      datetime: params[:datetime],
      skipped_cancelled: params[:skipped_cancelled],
      skipped_closed: params[:skipped_closed],
      next_occurrence:
    )
  end

  def move_to_next_meeting
    previous_index = presentation_previous_index

    call = move_to_next_meeting_service.call(
      start_time: @next_meeting_time,
      meeting_section: next_meeting_section
    )

    if !call.success?
      respond_with_flash_error(message: call.message)
    elsif @presentation_mode
      advance_presentation_after_move(previous_index, moved_to_next_meeting_message(call.result.meeting))
    else
      respond_with_next_meeting_move(call.result.meeting)
    end
  end

  def duplicate_in_next_meeting
    next_occurrence = resolve_next_meeting_occurrence
    return if next_occurrence.nil?

    duplicate_call = duplicate_agenda_item_in_meeting(next_occurrence)

    if duplicate_call.success?
      close_dialog_via_turbo_stream("duplicate-in-next-meeting-dialog")
      render_next_meeting_flash(:text_agenda_item_duplicated_in_next_meeting, next_occurrence)
      update_header_component_via_turbo_stream
      respond_with_turbo_streams
    else
      respond_with_flash_error(message: duplicate_call.message)
    end
  end

  def move_to_section_dialog
    meeting = @current_occurrence || @meeting_agenda_item.meeting

    respond_with_dialog MeetingAgendaItems::MoveToSectionDialogComponent.new(
      agenda_item: @meeting_agenda_item,
      meeting:,
      collapsed: params[:collapsed]
    )
  end

  def convert_to_work_package_dialog
    work_package = convert_to_work_package_service
      .build_work_package(meeting_agenda_item: @meeting_agenda_item)

    respond_with_dialog MeetingAgendaItems::ConvertToWorkPackage::CreateDialogComponent.new(
      work_package:,
      project: @project,
      meeting: @meeting,
      meeting_agenda_item: @meeting_agenda_item
    )
  end

  def refresh_convert_to_work_package_dialog
    work_package = convert_to_work_package_service
      .build_work_package(meeting_agenda_item: @meeting_agenda_item, params: permitted_params.update_work_package)

    form_component = MeetingAgendaItems::ConvertToWorkPackage::CreateFormComponent.new(
      work_package:,
      project: @project,
      meeting: @meeting,
      meeting_agenda_item: @meeting_agenda_item
    )

    update_via_turbo_stream(component: form_component)
    respond_with_turbo_streams
  end

  def convert_to_work_package
    call = convert_to_work_package_service.call(
      meeting_agenda_item: @meeting_agenda_item,
      work_package_params: permitted_params.update_work_package
    )

    if call.success?
      unless @meeting_agenda_item.meeting_section.backlog?
        reset_meeting_from_agenda_item
        update_header_component_via_turbo_stream
        update_sidebar_details_component_via_turbo_stream
      end
      replace_item_via_turbo_stream(current_occurrence: @current_occurrence,
                                    presentation_mode: @presentation_mode)
    else
      form_component = MeetingAgendaItems::ConvertToWorkPackage::CreateFormComponent.new(
        work_package: call.result,
        project: @project,
        meeting: @meeting,
        meeting_agenda_item: @meeting_agenda_item
      )
      update_via_turbo_stream(component: form_component, status: :bad_request)
    end

    respond_with_turbo_streams
  end

  def move_to_section
    section = move_to_section_target
    return refuse_move_in_section_dialog(I18n.t(:error_meeting_section_not_found)) if section.nil?

    call = append_agenda_item(section)
    return refuse_move_in_section_dialog(call.message) if call.failure?

    respond_to_agenda_move(call)
  end

  private

  def cancel_new_in_section
    if params[:meeting_section_id].present?
      meeting_section = find_meeting_section

      if meeting_section.agenda_items.empty?
        if meeting_section.backlog?
          collapsed = false
        end
        update_section_via_turbo_stream(form_hidden: true, meeting_section:, collapsed:, current_occurrence: @current_occurrence)
      end
    end

    update_new_component_via_turbo_stream(hidden: true, meeting_section:, current_occurrence: @current_occurrence)
    update_new_button_via_turbo_stream(disabled: false) unless meeting_section&.backlog?
  end

  def handle_successful_create
    if @relative_to.present?
      insert_agenda_item_relative_to(@relative_to, @insert_position)
      reset_meeting_from_agenda_item
      update_header_component_via_turbo_stream
      update_sidebar_details_component_via_turbo_stream
      add_relative_item_via_turbo_stream(relative_to: @relative_to, insert_position: @insert_position,
                                         current_occurrence: @current_occurrence)
    elsif @meeting_agenda_item.meeting_section.backlog?
      update_section_via_turbo_stream(meeting_section: @meeting_agenda_item.meeting_section, collapsed: false,
                                      current_occurrence: @current_occurrence)
    else
      reset_meeting_from_agenda_item
      # enable continue editing
      update_header_component_via_turbo_stream
      update_sidebar_details_component_via_turbo_stream
      add_item_via_turbo_stream(clear_slate: false, current_occurrence: @current_occurrence)
    end
  end

  def handle_failed_create(call)
    if @relative_to.present?
      update_relative_agenda_item_form_via_turbo_stream(
        relative_to: @relative_to,
        insert_position: @insert_position,
        meeting_agenda_item: @meeting_agenda_item,
        type: @agenda_item_type,
        current_occurrence: @current_occurrence
      )
    else
      update_new_component_via_turbo_stream(
        hidden: false, meeting_agenda_item: @meeting_agenda_item, type: @agenda_item_type,
        current_occurrence: @current_occurrence
      )
    end
    render_base_error_in_flash_message_via_turbo_stream(call.errors)
  end

  def insert_agenda_item_relative_to(relative_to, insert_position)
    relative_to.reload
    target_position = insert_position == "above" ? relative_to.position : relative_to.position + 1
    @meeting_agenda_item.insert_at(target_position)
  end

  def convert_to_work_package_service
    @convert_to_work_package_service ||=
      ::MeetingAgendaItems::ConvertToWorkPackageService.new(user: current_user, project: @project)
  end

  def update_agenda_item(params)
    ::MeetingAgendaItems::UpdateService
      .new(user: current_user, model: @meeting_agenda_item)
      .call(params)
  end

  def duplicate_agenda_item_in_meeting(target_meeting)
    include_outcomes = params.dig(:meeting_agenda_item, :include_outcomes)

    ::MeetingAgendaItems::CopyService
      .new(user: current_user, model: @meeting_agenda_item)
      .call(
        include_outcomes: ActiveModel::Type::Boolean.new.cast(include_outcomes),
        attributes: {
          meeting_id: target_meeting.id,
          meeting_section_id: params.dig(:meeting_agenda_item, :meeting_section_id)
        }
      )
  end

  def move_to_next_meeting_service
    @move_to_next_meeting_service ||= ::MeetingAgendaItems::MoveToNextMeetingService
      .new(user: current_user, meeting_agenda_item: @meeting_agenda_item)
  end

  def resolve_next_meeting_occurrence
    call = move_to_next_meeting_service.resolve_next_occurrence(start_time: @next_meeting_time)

    if call.success?
      call.result
    else
      respond_with_flash_error(message: call.message)
      nil
    end
  end

  def next_meeting_section
    MeetingSection.find_by(id: params.dig(:meeting_agenda_item, :meeting_section_id))
  end

  def moved_to_next_meeting_message(next_occurrence)
    t(:text_agenda_item_moved_to_next_meeting, date: format_date(next_occurrence.start_time))
  end

  def set_meeting
    @meeting = @project.meetings.visible.find(params[:meeting_id])
  end

  def find_meeting_section
    if params[:meeting_section_id] == @meeting.backlog&.id.to_s
      @meeting.backlog
    else
      @meeting.sections.find(params.expect(:meeting_section_id))
    end
  end

  # A section deleted while the form was open leaves the item without one to render in
  def restore_stale_section
    return if @meeting_agenda_item.meeting_section

    @meeting_agenda_item.restore_attributes(%w[meeting_id meeting_section_id])
  end

  # In case we updated the meeting as part of the service flow
  # it needs to be reassigned for the controller in order to get correct timestamps
  def reset_meeting_from_agenda_item
    @meeting = @meeting_agenda_item.meeting
  end

  def set_agenda_item_type
    @agenda_item_type = params[:type]&.to_sym
  end

  def set_meeting_agenda_item
    @meeting_agenda_item = @meeting.agenda_items.find(params.expect(:id))
  end

  def set_relative_insert
    return if params[:relative_to_id].blank?

    @relative_to = @meeting.agenda_items.find(params.expect(:relative_to_id))
    @insert_position = params[:insert_position]
  end

  def set_current_occurrence
    @current_occurrence = Meeting.visible.find_by(id: params[:current_occurrence])
  end

  def set_presentation_mode
    @presentation_mode = ActiveModel::Type::Boolean.new.cast(params[:presentation_mode])
    @slide = params[:slide]&.to_i if @presentation_mode
  end

  def meeting_agenda_item_params
    params
      .require(:meeting_agenda_item)
      .permit(:title, :duration_in_minutes, :presenter_id, :notes, :work_package_id, :lock_version, :meeting_section_id)
  end

  def generic_call_failure_response(call)
    # A failure might imply that the meeting was already closed and the action was triggered from a stale browser window
    # updating all components resolves the stale state of that window
    update_all_via_turbo_stream
    # show additional base error message
    render_base_error_in_flash_message_via_turbo_stream(call.errors)
  end

  def check_recurring_meeting_param
    if @meeting.closed? || !@meeting.recurring?
      return render_400
    end

    @next_meeting_time = DateTime.iso8601(params[:datetime]).utc
    @series = @meeting.recurring_meeting

    render_400 unless @next_meeting_time && @series.occurs_at?(@next_meeting_time)
  end

  def render_next_meeting_flash(base_key, next_occurrence)
    flash = OpPrimer::FlashComponent.new(scheme: :success)
    flash.with_content(I18n.t(base_key, date: format_date(next_occurrence.start_time)))
    flash.with_action_button(tag: :a, href: project_meeting_path(next_occurrence.project, next_occurrence)) do
      I18n.t(:label_view_meeting)
    end

    turbo_streams << flash.render_as_turbo_stream(view_context:, action: :flash)
  end

  def respond_with_next_meeting_move(next_occurrence)
    render_next_meeting_flash(:text_agenda_item_moved_to_next_meeting, next_occurrence)
    remove_item_via_turbo_stream(clear_slate: @meeting.agenda_items.empty?)
    update_header_component_via_turbo_stream
    respond_with_turbo_streams
  end

  def drop_agenda_item(list_id:, prev_id:)
    ::MeetingAgendaItems::DropService
      .new(user: current_user, meeting_agenda_item: @meeting_agenda_item, page_meeting: @meeting)
      .call(list_id:, prev_id:)
  end

  def append_agenda_item(section)
    ::MeetingAgendaItems::DropService
      .new(user: current_user, meeting_agenda_item: @meeting_agenda_item, page_meeting: @meeting)
      .call(list_id: section.id.to_s, append: true)
  end

  def refuse_move(message)
    return respond_with_refused_move(message) unless @presentation_mode

    render_error_flash_message_via_turbo_stream(message:)
    respond_with_turbo_streams(status: :unprocessable_content)
  end

  def move_to_section_target
    id = params.dig(:meeting_agenda_item, :meeting_section_id).to_s
    backlog = @meeting.backlog

    @meeting.sections.find_by(id:) || (backlog if backlog&.id.to_s == id)
  end

  def refuse_move_in_section_dialog(message)
    update_agenda_after_move_via_turbo_stream
    update_sidebar_state_component_via_turbo_stream
    update_via_turbo_stream(
      component: MeetingAgendaItems::MoveToSectionFormComponent.new(
        meeting: @meeting,
        agenda_item: @meeting_agenda_item.reload,
        collapsed: params[:collapsed],
        base_errors: [message]
      )
    )
    respond_with_turbo_streams(status: :unprocessable_content)
  end

  def respond_to_agenda_move(call)
    return respond_with_refused_move(call.message) if call.failure?

    update_agenda_after_move_via_turbo_stream
    respond_with_turbo_streams
  end

  def set_agenda_item_to_move
    refuse_move(I18n.t(:error_agenda_item_not_found)) unless find_agenda_item_to_move
  end

  def set_agenda_item_to_move_in_dialog
    return if find_agenda_item_to_move

    close_dialog_via_turbo_stream(MeetingAgendaItems::MoveToSectionDialogComponent::DIALOG_ID)
    refuse_move(I18n.t(:error_agenda_item_not_found))
  end

  def find_agenda_item_to_move
    scope = MeetingAgendaItem.where(meeting_id: @meeting.id)
    backlog = @meeting.backlog
    scope = scope.or(MeetingAgendaItem.where(meeting_section_id: backlog.id)) if backlog
    @meeting_agenda_item = scope.find_by(id: params.expect(:id))
  end
end
