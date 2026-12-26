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

class WorkPackagesController < ApplicationController
  include QueriesHelper
  include PaginationHelper
  include Layout
  include WorkPackagesControllerHelper
  include OpTurbo::ComponentStream
  include OpTurbo::FlashStreamHelper
  include WorkPackages::WithSplitView

  # For views showing the work package elsewhere to bring themselves up to date.
  UPDATED_EVENT_NAME = "op-dispatched:work-packages:updated"

  accept_rss_key_auth :index, :show
  accept_api_key_auth :show

  before_action :authorize_on_work_package,
                :project, only: %i[show generate_pdf_dialog generate_pdf status_report_json]
  before_action :authorize_export_on_work_package, only: %i[generate_pdf_dialog generate_pdf status_report_json]
  before_action :check_allowed_export,
                :protect_from_unauthorized_export, only: %i[index export_dialog]

  before_action :load_and_authorize_in_optional_project, only: %i[index new show copy export_dialog split_view split_create]
  before_action :authorize, only: %i[show_conflict_flash_message share_upsell]
  # assign_to_me is authorized by the contract of the update service it calls.
  authorization_checked! :index, :show, :new, :copy, :export_dialog, :generate_pdf_dialog, :generate_pdf,
                         :status_report_json, :split_view, :split_create, :assign_to_me

  before_action :load_and_validate_query, only: %i[index copy], unless: -> { request.format.html? }

  before_action :load_work_packages, only: :index, if: -> { request.format.atom? }
  before_action :load_and_validate_query_for_export, only: :export_dialog

  def index
    respond_to do |format|
      format.html do
        render :index,
               locals: { query: @query, project: @project, menu_name: project_or_global_menu }
      end

      format.any(*supported_list_formats) do
        export_list(request.format.symbol)
      end

      format.atom do
        atom_list
      end
    end
  end

  def split_view
    respond_to do |format|
      format.html do
        if turbo_frame_request?
          render "work_packages/split_view", layout: false
        else
          render :index,
                 locals: { query: @query, project: @project, menu_name: project_or_global_menu }
        end
      end
    end
  end

  def split_create
    respond_to do |format|
      format.html do
        if turbo_frame_request?
          render "work_packages/split_create", layout: false
        else
          render :index,
                 locals: { query: @query, project: @project, menu_name: project_or_global_menu }
        end
      end
    end
  end

  def show
    respond_to do |format|
      format.html do
        if show_route_incomplete?
          redirect_to_complete_route

          return
        end

        render :show,
               locals: { work_package:, menu_name: project_or_global_menu }
      end

      format.md { render_markdown_export }

      handle_standard_show_formats(format)
    end
  end

  def copy
    respond_to do |format|
      format.html do
        render :copy,
               locals: { query: @query, project: @project, menu_name: project_or_global_menu }
      end
    end
  end

  def new
    respond_to do |format|
      format.html do
        render :new,
               locals: { query: @query, project: @project, menu_name: project_or_global_menu }
      end
    end
  end

  def export_dialog
    respond_with_dialog WorkPackages::Exports::ModalDialogComponent.new(query: @query,
                                                                        project: @query.project,
                                                                        title: params[:title],
                                                                        pdf_export_type: params[:pdf_export_type])
  end

  def assign_to_me
    return respond_with_flash_error(message: I18n.t(:notice_file_not_found), status: :not_found) unless work_package

    call = WorkPackages::UpdateService
             .new(user: current_user, model: work_package)
             .call(assigned_to: current_user)

    render_assign_to_me_result(call)
    respond_with_turbo_streams
  rescue StandardError => e
    op_handle_error(e)
    respond_with_flash_error(message: I18n.t(:notice_internal_server_error, app_title: Setting.app_title),
                             status: :internal_server_error)
  end

  def generate_pdf_dialog
    respond_with_dialog WorkPackages::Exports::Generate::ModalDialogComponent.new(work_package: work_package, params: params)
  end

  def generate_pdf
    export = work_package_exporter.export!
    send_data(export.content, type: export.mime_type, filename: export.title)
  rescue ::Exports::ExportError => e
    flash[:error] = e.message
    redirect_back(fallback_location: work_package_path(work_package))
  end

  def status_report_json
    return head :not_found unless WorkPackage::Exports::StatusReportData.enabled_for?(work_package)

    exporter = WorkPackage::Exports::StatusReportJson.new(work_package, current_user:)
    send_data JSON.pretty_generate(exporter.export), type: "application/json", filename: exporter.filename
  end

  def work_package_exporter
    template_id = params[:template]
    template = work_package.type_variant.pdf_export_templates.find(template_id)
    if template_id == "status_report" && !template&.enabled
      raise ::Exports::ExportError, I18n.t("api_v3.errors.bad_request.pdf_export_template_not_enabled", template: template_id)
    end

    exporter = template&.exporter || WorkPackage::PDFExport::WorkPackageToPdf

    exporter.new(work_package, params)
  end

  def show_conflict_flash_message
    scheme = params[:scheme]&.to_sym || :danger

    render_flash_message_via_turbo_stream(
      component: WorkPackages::UpdateConflictComponent,
      scheme:,
      message: I18n.t("notice_locking_conflict_#{scheme}"),
      button_text: I18n.t("notice_locking_conflict_action_button")
    )

    respond_with_turbo_streams
  end

  def share_upsell
    render :share_upsell,
           locals: { menu_name: project_or_global_menu }
  end

  protected

  def api_key_auth_format? = request.format == Mime[:md]

  def load_and_validate_query_for_export
    if params[:query_id].present?
      # A saved query may be opened from a project other than the one it belongs to
      saved_query = Query.visible(current_user).find(params.expect(:query_id))
      @query = retrieve_query(saved_query.project)
    end

    load_and_validate_query
  end

  def export_list(mime_type)
    save_export_settings if params[:save_export_settings]&.to_bool

    job_id = WorkPackages::Exports::ScheduleService
               .new(user: current_user)
               .call(query: @query, mime_type:, params:)
               .result

    if request.headers["Accept"]&.include?("application/json")
      render json: { job_id: }
    else
      redirect_to job_status_path(job_id)
    end
  end

  def export_single(mime_type)
    exporter = Exports::Register
                 .single_exporter(WorkPackage, mime_type)
                 .new(work_package, params)

    export = exporter.export!
    send_data(export.content, type: export.mime_type, filename: export.title)
  rescue ::Exports::ExportError => e
    flash[:error] = e.message
    redirect_back(fallback_location: work_package_path(work_package))
  end

  def render_markdown_export
    export = Exports::Register.single_exporter(WorkPackage, :md).new(work_package).export!
    response.headers["Content-Disposition"] = %(inline; filename="#{export.title}")
    render markdown: export.content
  end

  def atom_journals
    render template: "journals/index",
           layout: false,
           content_type: "application/atom+xml",
           locals: { title: "#{Setting.app_title} - #{work_package}",
                     journals: }
  end

  private

  def split_view_base_route
    if @project
      project_work_packages_path(@project, request.query_parameters)
    else
      work_packages_path(request.query_parameters)
    end
  end

  def handle_standard_show_formats(format)
    format.any(*supported_single_formats) do
      export_allowed? ? export_single(request.format.symbol) : head(:forbidden)
    end

    format.atom do
      atom_journals
    end

    format.all do
      head :not_acceptable
    end
  end

  def save_export_settings
    return false unless @query.editable_by?(current_user)

    relevant_keys = %i[format columns show_relations show_descriptions long_text_fields
                       show_images gantt_mode gantt_width gantt_include_without_dates gantt_repeat_id
                       paper_size]

    user_settings = params.slice(*relevant_keys)

    if user_settings[:format] == "pdf"
      user_settings[:format] = "pdf_#{params[:pdf_export_type]}"
    end

    export_settings = @query.export_settings_for(user_settings[:format])
    export_settings.settings = user_settings
    return export_settings.touch unless export_settings.changed?

    export_settings.save
  end

  def authorize_on_work_package
    deny_access(not_found: true) unless work_package
  end

  def authorize_export_on_work_package
    deny_access unless export_allowed?
  end

  def export_allowed?
    current_user.allowed_in_work_package?(:export_work_packages, work_package)
  end

  def render_assign_to_me_result(call)
    if call.success?
      render_success_flash_message_via_turbo_stream(message: assigned_to_me_message)
      dispatch_event_via_turbo_stream(UPDATED_EVENT_NAME, detail: { work_package_id: work_package.id })
    else
      render_error_flash_message_via_turbo_stream(message: call.errors.full_messages.to_sentence)
    end
  end

  def assigned_to_me_message
    I18n.t("work_packages.assign_to_me.success", work_package: "#{work_package.formatted_id} #{work_package.subject}")
  end

  def per_page_param
    case params[:format]
    when "atom"
      Setting.feeds_limit.to_i
    else
      super
    end
  end

  def project
    @project ||= work_package&.project
  end

  def work_package
    return @work_package if defined?(@work_package)

    @work_package = WorkPackage.visible(current_user).find_by_display_id(params[:id])
  end

  def journals
    @journals ||= begin
      order =
        if current_user.wants_comments_in_reverse_order?
          Journal.arel_table["created_at"].desc
        else
          Journal.arel_table["created_at"].asc
        end

      work_package
        .journals
        .internal_visible
        .without_meeting_causes
        .changing
        .includes(:user)
        .order(order).to_a
    end
  end

  def index_redirect_path
    if @project
      project_work_packages_path(@project)
    else
      work_packages_path
    end
  end

  def load_work_packages
    @results = @query.results
    @work_packages =
      if @query.valid?
        @results
          .work_packages
          .page(page_param)
          .per_page(per_page_param)
      else
        []
      end
  end

  def login_back_url_params
    params.permit(:query_id, :state, :query_props, :type, :parent_id)
  end

  def redirect_to_complete_route
    # Redirect to the canonical show route: the work package's *current* display
    # identifier and its project's current slug. Upgrades historical semantic
    # aliases (and numeric ids in semantic mode) to the present identifier, and
    # fills in a missing project or tab.
    redirect_to action: "show",
                id: work_package.display_id,
                project_id: work_package.project.identifier,
                tab: params[:tab] || "activity"
  end

  def show_route_incomplete?
    params[:project_id].blank? ||
      params[:tab].blank? ||
      params[:id].to_s != work_package.display_id.to_s
  end
end
