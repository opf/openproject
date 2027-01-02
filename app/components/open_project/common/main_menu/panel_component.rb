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

module OpenProject
  module Common
    module MainMenu
      class PanelComponent < ApplicationComponent
        include Primer::AttributesHelper
        include Primer::ClassNameHelper
        include AccessibilityHelper

        def initialize(entry:, project:, selected_item_id:, **system_arguments)
          super()
          @entry = entry
          @project = project
          @selected_item_id = selected_item_id
          @system_arguments = system_arguments.except(:tag)
          @system_arguments[:tag] = :section
          @system_arguments[:role] = :group
          @system_arguments[:aria] = merge_aria(@system_arguments, { aria: { labelledby: heading_id } })
          @system_arguments[:classes] = class_names(
            @system_arguments[:classes],
            "op-main-menu-panel"
          )
        end

        private

        attr_reader :entry, :project, :selected_item_id

        def node = entry.node

        def caption = node.caption(project)

        def heading_id = "main-menu-panel-heading-#{node.name}"

        def header_link_data
          node.html_options[:data] || {}
        end
      end
    end
  end
end
