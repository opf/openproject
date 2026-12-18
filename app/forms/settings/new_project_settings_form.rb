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

module Settings
  class NewProjectSettingsForm < ApplicationForm
    settings_form do |f|
      f.check_box(
        name: :default_projects_public,
        **submitted_checked(:default_projects_public)
      )

      f.check_box(
        name: :default_projects_wiki,
        **submitted_checked(:default_projects_wiki)
      )

      f.check_box(
        name: :default_projects_internal_comments,
        caption: I18n.t(:setting_default_projects_internal_comments_caption),
        **submitted_checked(:default_projects_internal_comments)
      )

      locked_module_names.each do |name|
        f.hidden(name: "settings[default_projects_modules][]",
                 id: "default_projects_modules_#{name}_locked",
                 value: name,
                 scope_name_to_model: false)
      end

      f.check_box_group(
        name: :default_projects_modules,
        label: I18n.t(:setting_default_projects_modules)
      ) do |check_box_group|
        available_module_names.each do |name|
          check_box_group.check_box(
            value: name,
            label: helpers.project_module_label(name),
            checked: selected_module_names.include?(name) || locked_module_names.include?(name),
            disabled: locked_module_names.include?(name) || !Setting.default_projects_modules_writable?,
            caption: required_by_caption(name),
            data: { action: "change->refresh-on-form-changes#triggerTurboStream" }
          )
        end
      end

      f.select_list(
        name: :new_project_user_role_id,
        label: I18n.t(:setting_new_project_user_role_id),
        caption: I18n.t(:setting_new_project_user_role_id_caption),
        input_width: :medium,
        include_blank: false
      ) do |select|
        build_new_project_user_role_options(select)
      end

      f.submit
    end

    # @param submitted [Hash, ActionController::Parameters, nil] the posted settings to render
    #   instead of the stored ones, e.g. when refreshing the form while it is edited.
    def initialize(submitted: nil)
      super()
      @submitted = submitted
    end

    private

    # Disabled fields, e.g. ones set by configuration, are not submitted and keep their stored value.
    def submitted?(name)
      !@submitted.nil? && @submitted.key?(name.to_s)
    end

    def submitted_checked(name)
      return {} unless submitted?(name)

      { checked: @submitted[name.to_s] == "1" }
    end

    def available_module_names
      @available_module_names ||= OpenProject::AccessControl.available_project_modules(sorted: true).map(&:to_s)
    end

    def selected_module_names
      @selected_module_names ||= begin
        names = if @submitted.nil? || !Setting.default_projects_modules_writable?
                  Setting.default_projects_modules
                else
                  Array(@submitted["default_projects_modules"])
                end
        names.map(&:to_s) & available_module_names
      end
    end

    def modules_required_by
      @modules_required_by ||= OpenProject::AccessControl.modules_required_by(selected_module_names)
    end

    def locked_module_names
      @locked_module_names ||=
        Setting.default_projects_modules_writable? ? modules_required_by.keys & available_module_names : []
    end

    def required_by_caption(name)
      required_by = modules_required_by.fetch(name, [])

      return if required_by.empty?

      I18n.t(:module_required_by,
             scope: "settings.projects",
             count: required_by.size,
             modules: required_by.map { helpers.project_module_label(it) }.to_sentence)
    end

    def selected_role_id
      submitted?(:new_project_user_role_id) ? @submitted["new_project_user_role_id"].to_i : Setting.new_project_user_role_id
    end

    # Adds the role options to the new_project_user_role_id select. Roles that pass the
    # `assignable_to_project_creator` filter are listed first; the currently configured role is
    # always included even when it has lost required permissions (with a label suffix), so the
    # admin can see and change the current selection.
    def build_new_project_user_role_options(select)
      assignable = ProjectRole.assignable_to_project_creator.to_a
      assignable.each { |role| add_assignable_role_option(select, role) }

      configured = ProjectRole.givable.find_by(id: Setting.new_project_user_role_id)
      add_non_qualifying_role_option(select, configured) if configured && assignable.exclude?(configured)
    end

    def add_assignable_role_option(select, role)
      select.option(
        value: role.id.to_s,
        label: role.name,
        selected: selected_role_id == role.id
      )
    end

    def add_non_qualifying_role_option(select, role)
      select.option(
        value: role.id.to_s,
        label: I18n.t(:label_role_missing_permissions, role: role.name),
        selected: selected_role_id == role.id
      )
    end
  end
end
