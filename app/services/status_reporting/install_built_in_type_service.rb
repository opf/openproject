# frozen_string_literal: true

#-- copyright
# OpenProject is an open source project management software.
# Copyright (C) the OpenProject GmbH
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License version 3.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module StatusReporting
  class InstallBuiltInTypeService
    TEMPLATE = "status_report"
    STATES = {
      Workflow::DRAFT => ["Draft", :in_progress],
      Workflow::READY => ["Ready to send", :in_progress],
      Workflow::SENT => ["Sent", :closed]
    }.freeze

    def initialize(project_admin: nil)
      @project_admin = project_admin
    end

    def call
      Type.transaction do
        OpenProject::Mutex.with_advisory_lock(Type, Type::STATUS_REPORT_KEY, transaction: true) do
          Type.status_report || install
        end
      end
    end

    private

    def install
      initial_status = Status.default || Status.first
      return unless initial_status

      type = Type.find_by("LOWER(name) = LOWER(?)", Type::STATUS_REPORT_NAME)
      if type && !legacy_report_type?(type)
        Rails.logger.warn("Cannot install the built-in Status Report type because another type has this name.")
        return
      end

      adopt_reporter_values(type) if type
      type = install_type(type, initial_status)
      statuses = install_statuses(initial_status)
      install_workflows(type, initial_status, statuses)
      enable_module_for_existing_projects(type)
      type
    end

    def legacy_report_type?(type)
      type.variants.any? { |variant| variant.pdf_export_templates.find(TEMPLATE)&.enabled }
    end

    def install_type(type, initial_status)
      if type
        type.variants.update_all(enabled_in_new_projects: false)
        type.variants.reset
        type.update!(system_key: Type::STATUS_REPORT_KEY, name: Type::STATUS_REPORT_NAME)
      else
        type = create_type(initial_status)
      end

      variant = type.default_variant
      unless variant.pdf_export_templates.find(TEMPLATE).enabled
        variant.pdf_export_templates.toggle(TEMPLATE)
        variant.save!
      end

      type
    end

    def create_type(initial_status)
      Type.create!(name: Type::STATUS_REPORT_NAME,
                   system_key: Type::STATUS_REPORT_KEY,
                   color: initial_status.color,
                   allow_project_variants: true).tap do |type|
        variant = type.default_variant
        WorkPackageTypes::FormConfiguration::GenerateDefaultsService.new(variant.form_configuration, from: variant).call
      end
    end

    def install_statuses(initial_status)
      STATES.to_h do |key, (name, category)|
        status = Status.find_or_create_by!(system_key: key) do |record|
          record.name = available_status_name(name)
          record.category = category
          record.color = initial_status.color
          record.default_done_ratio = 0
        end
        [key, status]
      end
    end

    def available_status_name(name)
      return name unless Status.exists?(["LOWER(name) = LOWER(?)", name])

      prefixed_name = "#{Type::STATUS_REPORT_NAME} #{name}"
      candidate = prefixed_name
      suffix = 2
      while Status.exists?(["LOWER(name) = LOWER(?)", candidate])
        candidate = "#{prefixed_name} (#{suffix})"
        suffix += 1
      end
      candidate
    end

    def install_workflows(type, initial_status, statuses)
      draft, sent = statuses.values_at(Workflow::DRAFT, Workflow::SENT)
      roles = editing_roles
      project_admin = @project_admin || ProjectRole.in_new_project

      type.variants.group_by(&:workflow).each do |workflow, variants|
        target_workflow = separate_workflow(workflow, type, variants)
        starts = existing_statuses(type, variants) | [initial_status]
        add_editor_transitions(target_workflow, roles, starts, statuses)
        add_transition(target_workflow, project_admin, sent, draft) if project_admin
      end
    end

    def add_editor_transitions(workflow, roles, starts, statuses)
      draft, ready, sent = statuses.values_at(*Workflow::KEYS)
      transitions = (starts - statuses.values).map { |status| [status, draft] } + [[draft, ready], [ready, sent]]

      roles.product(transitions).each do |role, (from, to)|
        add_transition(workflow, role, from, to)
      end
    end

    def separate_workflow(workflow, type, variants)
      return workflow unless workflow.type_variants.where.not(type_id: type.id).exists?

      copy = ::Workflow.create!(name: ::Workflow.available_name("#{workflow.name} (#{Type::STATUS_REPORT_NAME})"))
      workflow.status_transitions.find_each do |transition|
        copy.status_transitions.create!(transition.attributes.slice("role_id", "old_status_id", "new_status_id",
                                                                    "author", "assignee"))
      end
      variants.each { |variant| variant.update!(workflow: copy) }
      copy
    end

    def existing_statuses(type, variants)
      project_ids = type.project_types.where(variant_id: variants.map(&:id)).select(:project_id)
      ids = type.work_packages.where(project_id: project_ids).select(:status_id)
      Status.where(id: ids).to_a
    end

    def editing_roles
      [ProjectRole.givable, WorkPackageRole.all].flat_map do |roles|
        roles.includes(:role_permissions).select { |role| role.has_permission?(:edit_work_packages) }
      end
    end

    def add_transition(workflow, role, old_status, new_status)
      workflow.status_transitions.find_or_create_by!(role:, old_status:, new_status:, author: false, assignee: false)
    end

    def adopt_reporter_values(type)
      type.work_packages.includes(:project).find_each do |work_package|
        reporter = legacy_reporter(work_package)
        work_package.update_columns(reporter_id: reporter.id) if reporter.is_a?(User) && work_package.reporter_id != reporter.id
      end
    end

    def legacy_reporter(work_package)
      settings = work_package.type_variant.pdf_export_templates.settings_for(TEMPLATE)
      field_id = settings[:reporter_custom_field_id]
      return if field_id.blank?

      field = work_package.available_custom_fields.find { |candidate| field_id.to_s == candidate.id.to_s }
      work_package.typed_custom_value_for(field) if field&.field_format == "user" && !field.multi_value?
    end

    def enable_module_for_existing_projects(type)
      EnabledModule.where(project_id: type.project_types.select(:project_id), name: "work_package_tracking")
                   .find_each do |enabled_module|
        EnabledModule.find_or_create_by!(project_id: enabled_module.project_id, name: "status_reporting")
      end
    end
  end
end
