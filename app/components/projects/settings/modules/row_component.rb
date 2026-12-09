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
      class RowComponent < ApplicationComponent
        include OpPrimer::ComponentHelpers
        include ProjectModulesHelper

        def initialize(project:, name:, required_by:, unavailable_dependencies: [])
          super

          @project = project
          @name = name.to_s
          @required_by = required_by
          @unavailable_dependencies = unavailable_dependencies
        end

        private

        def module_label = project_module_label(@name)

        def toggle_path
          toggle_project_settings_modules_path(@project, name: @name)
        end

        def toggle_checked? = @project.module_enabled?(@name)

        def required? = @required_by.any? && toggle_checked?

        def required_by_text
          t(".required_by",
            count: @required_by.size,
            modules: @required_by.map { project_module_label(it) }.to_sentence)
        end

        def enterprise_upsell? = project_module_upsell?(@name)

        def unavailable_dependencies? = @unavailable_dependencies.any?

        def unavailable_dependencies_text
          t(".unavailable_dependencies",
            count: @unavailable_dependencies.size,
            modules: @unavailable_dependencies.map { project_module_label(it) }.to_sentence)
        end
      end
    end
  end
end
