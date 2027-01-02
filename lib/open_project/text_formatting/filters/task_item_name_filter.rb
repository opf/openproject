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
    class TaskItemNameFilter < DomFilter
      def call
        doc.css("span[data-task]").each do |span|
          move_blocks_after(span)
          next if span.children.any? { TaskItemTransformer.visible_text?(it) }

          span["data-task"] = "#{span['data-task']}-unnamed"
        end

        doc
      end

      private

      def move_blocks_after(span)
        node = span.css("*").find { !TaskItemTransformer.phrasing?(it) }
        return unless node

        node = split_parent_at(node) while node.parent != span
        span.add_next_sibling(from(node))
      end

      def split_parent_at(node)
        parent = node.parent
        return parent unless node.previous_sibling

        tail = parent.add_next_sibling(parent.document.create_element(parent.name, parent.to_h.except("id")))
        tail.add_child(from(node))
        tail
      end

      def from(node)
        node.xpath("self::node() | following-sibling::node()")
      end
    end
  end
end
