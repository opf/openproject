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

module WorkPackages
  # Splits the descendants of the work packages about to be deleted into those
  #  - that the user may see and delete, so they go with their root
  #  - and the rest, which survive and only lose their parent
  class DeletionPlan
    def initialize(roots:, user:, include_descendants:, contract_class: WorkPackages::DeleteContract)
      @roots = roots
      @user = user
      @include_descendants = include_descendants
      @contract_class = contract_class
    end

    def work_packages
      roots + deleted_descendants
    end

    def deleted_descendants
      partition[:deleted]
    end

    def deleted_descendants_under(root)
      partition[:deleted_by_root][root.id] || []
    end

    def unlinked_descendants
      partition[:unlinked]
    end

    def unlinked_descendants?
      unlinked_descendants.any?
    end

    def visible_unlinked_descendants
      @visible_unlinked_descendants ||=
        unlinked_descendants.select { |descendant| visible_descendant_ids.include?(descendant.id) }
    end

    def hidden_unlinked_count
      unlinked_descendants.size - visible_unlinked_descendants.size
    end

    private

    attr_reader :roots, :user, :contract_class

    def include_descendants? = @include_descendants

    # Unlinking a survivor is a side effect of the deletion, so this deliberately does not consider the
    # "manage_subtasks" permission.
    def deleted_with_roots?(descendant)
      include_descendants? && visible_descendant_ids.include?(descendant.id) && deletable?(descendant)
    end

    def deletable?(descendant)
      contract_class.new(descendant, user).validate
    end

    def root_ids
      @root_ids ||= roots.map(&:id)
    end

    def descendants
      @descendants ||= WorkPackage
        .where(id: descendant_ids)
        .includes(:project, :type, :status)
        .order(:id)
        .to_a
    end

    def descendant_ids
      @descendant_ids ||= WorkPackageHierarchy
        .where(ancestor_id: root_ids)
        .where("generations > 0")
        .distinct
        .pluck(:descendant_id) - root_ids
    end

    def visible_descendant_ids
      @visible_descendant_ids ||= WorkPackage
        .where(id: descendant_ids)
        .visible(user)
        .pluck(:id)
        .to_set
    end

    def partition
      @partition ||= begin
        partition = { deleted: [], unlinked: [], deleted_by_root: {} }
        queue = root_ids.flat_map { |root_id| children_to_visit(root_id, root_id) }

        until queue.empty?
          root_id, descendant = queue.shift

          if deleted_with_roots?(descendant)
            record_deleted(partition, descendant, root_id)
            queue.concat(children_to_visit(descendant.id, root_id))
          else
            partition[:unlinked] << descendant
          end
        end

        partition
      end
    end

    def record_deleted(partition, descendant, root_id)
      partition[:deleted] << descendant
      (partition[:deleted_by_root][root_id] ||= []) << descendant
    end

    def children_to_visit(parent_id, root_id)
      descendants_by_parent[parent_id].to_a.map { |descendant| [root_id, descendant] }
    end

    def descendants_by_parent
      @descendants_by_parent ||= descendants.group_by(&:parent_id)
    end
  end
end
