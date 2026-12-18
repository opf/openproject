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
  module Categories
    class AssigneeConflict
      Suggestion = Data.define(:category, :assignee)
      Candidate = Data.define(:assignee, :category_names)

      def initialize(project:, category_ids:, assignee: nil)
        @project = project
        @category_ids = category_ids
        @assignee = assignee
      end

      def resolution
        if assignee.nil?
          case candidates.size
          when 0 then :none
          when 1 then :assign
          else :ask
          end
        elsif candidates.any?
          :ask
        else
          :none
        end
      end

      def default_assignee
        candidates.first&.assignee if resolution == :assign
      end

      def suggestions
        @suggestions ||= begin
          categories = project.categories.where(id: category_ids).alphabetical.to_a
          eligible = Category.eligible_default_assignees(categories.map(&:id), project).index_by(&:id)

          categories.filter_map do |category|
            principal = eligible[category.assigned_to_id]
            Suggestion.new(category:, assignee: principal) if principal
          end
        end
      end

      def candidates
        @candidates ||= suggestions
          .reject { it.assignee.id == assignee&.id }
          .group_by { it.assignee.id }
          .values
          .map { build_candidate(it) }
      end

      attr_reader :assignee

      def candidate_category_names
        candidates.flat_map(&:category_names)
      end

      private

      attr_reader :project, :category_ids

      def build_candidate(group)
        Candidate.new(assignee: group.first.assignee, category_names: group.map { it.category.name })
      end
    end
  end
end
