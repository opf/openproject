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

module ProjectEnablement
  # The actions of a page following the "Project enablement" pattern. The including controller
  # authorizes the request and implements #project_enablement, returning its Definition.
  module ControllerActions
    extend ActiveSupport::Concern

    include OpTurbo::ComponentStream
    include FlashMessagesOutputSafetyHelper

    NAME_FILTER_KEY = ::Queries::Projects::Filters::NameAndIdentifierFilter.key.to_s
    RELOAD_EVENT_NAME = "op-dispatched:project-enablement:changed"

    included do
      helper_method :project_enablement_page
    end

    def index
      respond_to do |format|
        format.html
        format.turbo_stream do
          update_via_turbo_stream(component: project_enablement_table)
          respond_with_turbo_streams
        end
      end
    end

    def new
      respond_with_dialog ProjectEnablement::AddDialogComponent.new(definition: project_enablement)
    end

    def candidates
      tree = ProjectEnablement::TreeComponent.new(
        definition: project_enablement,
        nodes: ::Project.build_projects_hierarchy(candidate_projects),
        builder: ActionView::Helpers::FormBuilder.new("", nil, view_context, {}),
        form_name: params[:name]
      )

      render tree, layout: false
    end

    def create
      projects = project_enablement.candidate_projects.where(id: chosen_project_ids)
      return refuse_empty_selection if projects.empty?

      result = project_enablement.enable(projects, include_sub_items: params[:include_sub_items] == "1")
      respond_with_outcome(result, dialog_id: ProjectEnablement::AddFormComponent::DIALOG_ID)
    end

    def menu
      invoker = selected_projects.find(params.expect(:invoker_id))
      menu = ProjectEnablement::RowMenuComponent.new(
        definition: project_enablement, invoker:, projects: selected_projects.to_a
      )

      render menu, layout: false
    end

    def removal
      respond_with_dialog ProjectEnablement::BulkRemoveDialogComponent.new(
        definition: project_enablement, projects: selected_projects
      )
    end

    def destroy
      result = if selected_projects.any?
                 project_enablement.disable(selected_projects)
               else
                 ServiceResult.failure(errors: I18n.t(:notice_project_not_found))
               end

      respond_with_outcome(result, dialog_id: ProjectEnablement::BulkRemoveDialogComponent::DIALOG_ID)
    end

    def enable_all
      result = project_enablement.toggle_all(params[:value] == "1")

      if result.success?
        flash[:notice] = I18n.t(:notice_successful_update)
      else
        flash[:error] = join_flash_messages(error_messages(result.errors))
      end

      reload_page_via_turbo_stream
      respond_with_turbo_streams
    end

    private

    def project_enablement = raise(SubclassResponsibilityError)

    def project_enablement_page
      ProjectEnablement::PageComponent.new(
        definition: project_enablement,
        query: project_enablement_query,
        table: project_enablement_table
      )
    end

    def project_enablement_table
      ProjectEnablement::TableComponent.new(
        rows: helpers.paginate_within_bounds(enabled_rows),
        definition: project_enablement,
        filtered: project_name_term.present?
      )
    end

    # Only drives the search field; the rows come from the definition.
    def project_enablement_query
      ProjectQuery.new(name: "project-enablement") do |query|
        query.where(:name_and_identifier, "~", [project_name_term]) if project_name_term.present?
      end
    end

    def enabled_rows
      matching_name(project_enablement.enabled_projects.order(:lft), project_name_term)
    end

    def candidate_projects
      matching = matching_name(project_enablement.candidate_projects.order(:lft), params[:query].to_s.strip)
      project_enablement.candidate_projects.order(:lft).self_and_ancestors_of(matching).to_a
    end

    def matching_name(scope, term)
      return scope if term.blank?

      ::Queries::Projects::Filters::NameAndIdentifierFilter
        .create!(operator: "~", values: [ActiveRecord::Base.sanitize_sql_like(term)])
        .apply_to(scope)
    end

    def project_name_term
      @project_name_term ||= requested_filters
                               .select { |filter| filter[:attribute].to_s == NAME_FILTER_KEY }
                               .flat_map { |filter| Array(filter[:values]) }
                               .first.to_s.strip
    end

    def requested_filters
      return [] if params[:filters].blank?

      Array(::Queries::ParamsParser.parse(params)[:filters])
    rescue StandardError
      []
    end

    # The add dialog's tree posts each picked node as a JSON payload, not as a bare id.
    def chosen_project_ids
      Array(params[ProjectEnablement::AddFormComponent::FIELD_NAME]).filter_map do |payload|
        JSON.parse(payload)["nodeId"].presence&.to_i
      rescue JSON::ParserError, TypeError
        nil
      end
    end

    # The menu sends the selection as `ids[]`, the dialogs as `project_ids[]`. Restricted to projects
    # the table offers actions for, so a crafted request cannot act on any other project.
    def selected_projects
      @selected_projects ||= project_enablement
                               .removable_projects
                               .where(id: Array(params[:project_ids].presence || params[:ids]))
                               .order(:lft)
    end

    def refuse_empty_selection
      update_via_turbo_stream(
        component: ProjectEnablement::AddFormComponent.new(
          definition: project_enablement,
          validation_message: project_enablement.t("add_dialog.no_projects_selected")
        ),
        status: :bad_request
      )
      respond_with_turbo_streams
    end

    def respond_with_outcome(result, dialog_id:)
      close_dialog_via_turbo_stream(dialog_id)
      dispatch_event_via_turbo_stream(RELOAD_EVENT_NAME)

      if result.success?
        render_success_flash_message_via_turbo_stream(message: I18n.t(:notice_successful_update))
      else
        render_error_flash_message_via_turbo_stream(message: join_flash_messages(error_messages(result.errors)))
      end

      respond_to_with_turbo_streams(status: result.success? ? :ok : :unprocessable_content)
    end

    def error_messages(errors)
      Array(errors).flat_map { |error| error.respond_to?(:full_messages) ? error.full_messages : error.to_s }
    end
  end
end
