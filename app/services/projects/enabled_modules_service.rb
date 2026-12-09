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

##
# Adds and removes modules from a project
#
module Projects
  class EnabledModulesService < ::BaseServices::BaseContracted
    def initialize(user:, model:, contract_class: ::Projects::EnabledModulesContract)
      super(user:, contract_class:)
      self.model = model
    end

    private

    def validate_params
      model.reload

      errors = ActiveModel::Errors.new(model)
      errors.add(:base, :error_unauthorized) unless user.allowed_in_project?(:select_project_modules, model)
      errors.add(:enabled_modules, :inclusion) if enabling? && available_module_names.exclude?(module_name)

      ServiceResult.new(success: errors.empty?, result: model, errors:)
    end

    # Modules that are no longer available are kept as they are unless they are the ones being
    # disabled, but their dependencies are not reinstated, so that a dependency can still be disabled.
    def before_perform(_service_result)
      unavailable = model.enabled_module_names - available_module_names - (enabling? ? [] : [module_name])
      selected = OpenProject::AccessControl.available_modules_with_dependencies(toggled_available_module_names)

      model.enabled_module_names = unavailable + selected

      super
    end

    def toggled_available_module_names
      selected = model.enabled_module_names & available_module_names

      enabling? ? selected + [module_name] : selected - [module_name]
    end

    def module_name = params[:module_name].to_s

    def enabling? = params[:enabled]

    def available_module_names
      @available_module_names ||= OpenProject::AccessControl.available_project_modules.map(&:to_s)
    end

    def persist(call)
      # Nothing to do any more
      call
    end

    def after_perform(call)
      super.tap do
        # Ensure the project is touched to update its cache key
        model.touch
      end
    end
  end
end
