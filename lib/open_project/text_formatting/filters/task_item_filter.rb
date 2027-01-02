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

module OpenProject::TextFormatting
  module Filters
    class TaskItemFilter < ElementFilter
      Task = Data.define(:checked, :named)

      TASKS = {
        "checked" => Task.new(checked: true, named: true),
        "unchecked" => Task.new(checked: false, named: true),
        "checked-unnamed" => Task.new(checked: true, named: false),
        "unchecked-unnamed" => Task.new(checked: false, named: false)
      }.freeze

      match_elements "span[data-task], li[data-task], ul[data-task-list], ol[data-task-list]"

      private

      def process(element)
        case element.tag_name
        when "span" then process_span(element)
        when "li"
          element.remove_attribute("data-task")
          add_css_class(element, "op-uc-list--item_task")
        else
          element.remove_attribute("data-task-list")
          add_css_class(element, "op-uc-list_task-list")
        end
      end

      def process_span(element)
        task = TASKS[element["data-task"]]
        element.remove_attribute("data-task")
        return unless task

        element.tag_name = "label"
        element.prepend("#{checkbox_html(task)} ", as: :html)
      end

      def checkbox_html(task)
        attributes = +'type="checkbox" class="op-uc-list--task-checkbox" disabled'
        attributes << " checked" if task.checked
        attributes << %( aria-label="#{ERB::Util.html_escape(unnamed_label(task))}") unless task.named
        "<input #{attributes}>"
      end

      def unnamed_label(task)
        I18n.t(task.checked ? "text_formatting.task_completed" : "text_formatting.task_incomplete")
      end
    end
  end
end
