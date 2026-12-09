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

module Projects
  module Settings
    module Modules
      class IndexComponent < ApplicationComponent
        include OpPrimer::ComponentHelpers
        include OpTurbo::Streamable

        def initialize(project:)
          super

          @project = project
        end

        private

        def module_names
          (available_module_names + disable_only_module_names).sort_by { I18n.t(:"project_module_#{it}") }
        end

        def required_by
          @required_by ||= OpenProject::AccessControl.modules_required_by(@project.enabled_module_names & available_module_names)
        end

        def unavailable_dependencies(name)
          return [] unless disable_only_module_names.include?(name)

          OpenProject::AccessControl.unavailable_dependencies(name)
        end

        def available_module_names
          @available_module_names ||= OpenProject::AccessControl.available_project_modules.map(&:to_s)
        end

        def disable_only_module_names
          @disable_only_module_names ||=
            OpenProject::AccessControl.project_modules_lacking_dependencies.map(&:to_s) & @project.enabled_module_names
        end
      end
    end
  end
end
