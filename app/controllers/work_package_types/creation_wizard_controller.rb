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

module WorkPackageTypes
  # Guided, multi-step creation of a work package type, or of a variant of one.
  class CreationWizardController < ApplicationController
    include AddressesVariant
    include ::WorkPackageTypes::ConfiguredInScope
    include ::WorkPackageTypes::VariantRoutes
    include OpTurbo::ComponentStream
    include ::WorkPackageTypes::ProjectsTab::TableRefresh
    include ::FormConfigurations::EditorRecords

    layout "no_menu"

    helper_method :adding_variant?
    before_action :find_type, only: %i[show update projects]
    before_action :find_variant, only: %i[show update projects]
    before_action :set_current_step, only: %i[show update]
    before_action :set_back_url
    before_action :set_started_ids

    def show
      load_query if @current_step == :projects
      reconcile_editor_records(wizard_variant.form_configuration) if editing_started_form?
    end

    # The projects step's filters ask for its table here rather than from the step's own address,
    # which a Turbo form submission redirects to with the same turbo-stream Accept header.
    def projects
      return render_404 unless Wizard::Steps.available?(:projects, @variant)

      load_query
      update_via_turbo_stream(component: projects_table_component)
      respond_with_turbo_streams
    end

    def new # rubocop:disable Metrics/AbcSize
      if params[:type_id]
        @type = ::Type.find(params.expect(:type_id))
        return render_404 if variant_scope_project && !@type.allow_project_variants?

        @variant = @type.variants.new(project: variant_scope_project)
      else
        @type = Type.new
      end

      @current_step = params[:step].to_s == Wizard::Steps::FIRST_EDITABLE.to_s ? Wizard::Steps::FIRST_EDITABLE : Wizard::Steps.first
      render :show
    end

    def create
      return create_variant if params[:type_id]

      create_type
    end

    def update
      case @current_step
      when :details
        update_details
      when :defaults
        update_defaults
      when :form_configuration
        update_form_configuration
      when :workflows
        update_workflows
      else
        advance
      end
    end

    private

    def create_type
      service_call = WorkPackageTypes::CreateService.new(user: current_user).call(details_params)
      @type = @variant = service_call.result

      if service_call.success?
        reuse_existing_workflow
        reuse_existing_form
        redirect_to_step Wizard::Steps.next_after(Wizard::Steps::FIRST_EDITABLE, @variant)
      else
        @current_step = Wizard::Steps::FIRST_EDITABLE
        render :show, status: :unprocessable_content
      end
    end

    def reuse_existing_workflow
      variant = @type.default_variant
      started_id = variant.workflow_id
      reusable = reusable_workflow(started_id)
      return keep_as_started_workflow(started_id) if reusable.nil?

      variant.update!(workflow: reusable)
      # Read back rather than reusing the built instance, whose type_variants are still in memory.
      Workflow.find(started_id).destroy
    end

    def reusable_workflow(started_id)
      candidates = Workflow.where.not(id: started_id).in_display_order
      candidates.where(id: TypeVariant.select(:workflow_id)).first || candidates.first
    end

    # Lacking one to reuse, the type keeps the record created with it, which the wizard then
    # treats as one it started: named on Continue, discarded once abandoned.
    def keep_as_started_workflow(id) = @started_workflow_id = id
    def keep_as_started_form(id) = @started_form_configuration_id = id

    def reuse_existing_form
      variant = @type.default_variant
      started_id = variant.form_configuration_id
      reusable = ::FormConfiguration.where.not(id: started_id).in_display_order.first
      return keep_as_started_form(started_id) if reusable.nil?

      variant.update!(form_configuration: reusable)
      ::FormConfiguration.find(started_id).destroy!
    end

    def editing_started_form?
      @current_step == :form_configuration &&
        @started_form_configuration_id.present? &&
        wizard_variant.form_configuration_id == @started_form_configuration_id
    end

    def create_variant
      @type = ::Type.find(params.expect(:type_id))
      service_call = WorkPackageTypes::CreateVariantService
                       .new(user: current_user, type: @type)
                       .call(new_variant_params)
      @variant = service_call.result

      if service_call.success?
        redirect_to_step Wizard::Steps.next_after(Wizard::Steps::FIRST_EDITABLE, @variant)
      else
        @current_step = Wizard::Steps::FIRST_EDITABLE
        render :show, status: :unprocessable_content
      end
    end

    def update_details
      return update_variant_details if adding_variant?

      service_call = WorkPackageTypes::UpdateService
                       .new(user: current_user, model: @type, contract_class: WorkPackageTypes::UpdateDetailsContract)
                       .call(details_params)

      if service_call.success?
        advance
      else
        render :show, status: :unprocessable_content
      end
    end

    def update_variant_details
      service_call = WorkPackageTypes::UpdateService
                       .new(user: current_user, model: @variant, contract_class: UpdateVariantContract)
                       .call(variant_details_params)

      if service_call.success?
        advance
      else
        render :show, status: :unprocessable_content
      end
    end

    # A Linked aspect renders read-only and submits nothing, so there is nothing to
    # persist and the values on screen belong to the source type.
    def update_defaults
      return advance if @variant.linked?(TypeVariant::DEFAULTS)

      service_call = WorkPackageTypes::UpdateService
                       .new(user: current_user, model: @variant,
                            contract_class: WorkPackageTypes::UpdateDefaultsContract)
                       .call(patterns: Forms::DefaultsFormModel.to_patterns(defaults_params),
                             default_work_package_description: defaults_params[:default_work_package_description])

      if service_call.success?
        advance
      else
        render :show, status: :unprocessable_content
      end
    end

    def update_form_configuration
      return advance if @variant.project_owned?

      discard_abandoned(::FormConfiguration, @started_form_configuration_id)
      form = @variant.form_configuration
      return name_reference(form, ::FormConfigurations::UpdateService) if params[:form_configuration].present?
      return advance unless form&.used_by_one_variant?

      ask_for_name_if_started(form, @started_form_configuration_id)
    end

    def update_workflows
      return advance if @variant.project_owned?

      discard_abandoned(::Workflow, @started_workflow_id)
      workflow = @variant.workflow
      return name_reference(workflow, ::Workflows::UpdateService) if params[:workflow].present?
      return advance unless workflow&.used_by_one_variant?
      return render :show, status: :unprocessable_content unless update_matrix.success?

      ask_for_name_if_started(workflow, @started_workflow_id)
    end

    def discard_abandoned(model_class, started_id)
      NamedReferences::DiscardStartedService.new(model_class:).call(started_id)
    end

    def ask_for_name_if_started(record, started_id)
      record.id == started_id ? ask_for_name(record) : advance
    end

    def ask_for_name(record)
      respond_with_dialog(naming_dialog(record)) { |format| format.html { advance } }
    end

    def name_reference(record, service_class)
      service_call = service_class.new(user: current_user, model: record).call(**naming_params(record))
      return advance if service_call.success?

      respond_with_dialog naming_dialog(service_call.result), status: :unprocessable_content
    end

    def naming_dialog(record)
      url = variant_creation_wizard_path(variant_scope_project, wizard_variant, step: @current_step, **carried_params)

      NamedReferences::NameDialogComponent.new(record:,
                                               model_class: record.class,
                                               ask_copy_source: false,
                                               creating: true,
                                               url:)
    end

    def naming_params(record)
      params.expect(record.model_name.param_key => %i[name description default_status_id]).to_h.symbolize_keys
    end

    # The matrix submits its inputs with the wizard form, along with the roles and
    # transition tab it was showing, so that only that slice is rewritten. Without a tab
    # the lazily loaded matrix never rendered, and there is nothing to persist.
    def update_matrix
      return ServiceResult.success unless params.key?(:tab)

      context = ::Workflows::MatrixContext.new(workflow: @variant.workflow,
                                               variant: @variant,
                                               tab: params[:tab],
                                               role_ids: params[:role_ids],
                                               wizard: true)

      ::Workflows::MatrixUpdateService
        .new(context:)
        .call(status: params[:status], indeterminate_status: params[:indeterminate_status])
    end

    def advance
      redirect_to_step Wizard::Steps.next_after(@current_step, @variant)
    end

    def redirect_to_step(step)
      if step
        redirect_to variant_creation_wizard_path(variant_scope_project, wizard_variant, step:, **carried_params),
                    status: :see_other
      else
        flash[:notice] = t("types.creation_wizard.success")
        redirect_back_or_default(helpers.variant_scope_types_path, status: :see_other)
      end
    end

    # The wizard hands this straight to the cancel button, so it is validated here rather than
    # where it is rendered.
    def set_back_url
      @back_url = RedirectPolicy.new(params[:back_url], hostname: request.host, default: nil).redirect_url
    end

    def carried_params
      {
        back_url: @back_url,
        started_form_configuration_id: @started_form_configuration_id,
        started_workflow_id: @started_workflow_id
      }.compact
    end

    def set_started_ids
      @started_form_configuration_id = NamedReferences::DiscardStartedService.id_in(params, ::FormConfiguration)
      @started_workflow_id = NamedReferences::DiscardStartedService.id_in(params, ::Workflow)
    end

    # @variant is the type itself while a type is being created until there is a variant to be used
    def wizard_variant
      adding_variant? ? @variant : @type.default_variant
    end

    def adding_variant? = @variant.is_a?(TypeVariant) && !@variant.is_default_variant?

    def wizard? = true

    def find_type
      @type = ::Type.find(params.expect(:type_id))
    end

    def addressed_type = @type

    def find_variant
      @variant = addressed_variant(among: @type.variants.non_default_variants)
    end

    def set_current_step
      @current_step = Wizard::Steps.for_key(params[:step]) || Wizard::Steps.first

      render_404 unless Wizard::Steps.available?(@current_step, @variant)
    end

    def details_params
      params.expect(type: %i[name description color_id is_milestone is_in_roadmap allow_project_variants])
    end

    def variant_details_params
      params.expect(type_variant: %i[variant_name description])
    end

    # The owner is the project this was routed through, merged last so that it wins over anything
    # the body carries under that name.
    def new_variant_params
      variant_details_params.to_h.merge(project: variant_scope_project)
    end

    def defaults_params
      @defaults_params ||= params.expect(
        work_package_types_forms_defaults_form_model: %i[subject_configuration pattern default_work_package_description]
      ).to_h
    end
  end
end
