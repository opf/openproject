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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Planner
  class OpenTodosComponent < BaseComponent
    private

    def bucket_name(bucket) = t("planner.buckets.#{bucket.name}.title")

    def add_button_arguments(bucket)
      { tag: :a, size: :small, href: new_dialog_planner_tasks_path(bucket: bucket.name), data: { controller: "async-dialog" },
        aria: { label: t("planner.add_todo_to", bucket: bucket_name(bucket)) }, test_selector: "planner-new-in-#{bucket.name}" }
    end

    def root_data
      {
        test_selector: "planner-open-todos",
        controller: "sortable-lists",
        sortable_lists_optimistic_value: true,
        sortable_lists_move_url_templates_value: { DRAG_TYPE => drop_url_template }.to_json,
        **%w[list item scrollable].to_h do |part|
          [:"sortable_lists_sortable_lists__#{part}_outlet", "##{wrapper_key} [data-controller~='sortable-lists--#{part}']"]
        end
      }
    end

    def bucket_box_arguments(bucket)
      list_box_arguments(bucket.name, bucket_name(bucket), accepts: DRAG_TYPE).deep_merge(
        data: { sortable_lists__list_drop_position_value: (newest_first?(bucket) ? "start" : "end") }
      )
    end

    # Deferring takes a date, so to-dos can only be dragged out of here.
    def deferred_box_arguments = list_box_arguments(Placement::DEFERRED, t("planner.deferred"), accepts: "none")

    def list_box_arguments(id, name, accepts:)
      {
        padding: :condensed,
        test_selector: "planner-bucket-#{id}",
        data: {
          controller: "sortable-lists--list",
          sortable_lists__list_type_value: DRAG_TYPE,
          sortable_lists__list_accepted_type_value: accepts,
          sortable_lists__list_id_value: id,
          sortable_lists__list_name_value: name
        }
      }
    end

    def item_arguments(work_package)
      {
        id: "planner-todo-#{work_package.id}",
        test_selector: "planner-todo",
        data: {
          controller: "sortable-lists--item",
          sortable_lists__item_id_value: work_package.id,
          sortable_lists__item_type_value: DRAG_TYPE,
          sortable_lists__item_label_value: work_package.subject
        }
      }
    end

    def drop_url_template
      drop_planner_task_path("__id__", view: view.param).sub("__id__", "{id}")
    end

    def add_component(bucket)
      if adding.to_s == bucket.name
        TodoInputComponent.new(group: bucket.name, view:, task_fields: { bucket: bucket.name })
      else
        AddTodoComponent.new(group: bucket.name, view:)
      end
    end

    # To-dos are added where they end up: on top of the backlog, but last among what is next.
    def newest_first?(bucket) = bucket.name == Placement::BACKLOG
  end
end
