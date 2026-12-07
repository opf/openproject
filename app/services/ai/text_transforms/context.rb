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

module AI
  module TextTransforms
    class Context
      COMMENTS = "comments"

      attr_reader :work_package, :project, :type, :area

      def self.for_work_package(work_package, area: :work_package_description)
        new(work_package:, project: work_package.project, type: work_package.type, area:)
      end

      def self.for_new_work_package(project:, type:)
        new(work_package: nil, project:, type:, area: :work_package_description)
      end

      def self.none
        new(work_package: nil, project: nil, type: nil, area: :other_editors)
      end

      def initialize(work_package:, project:, type:, area:)
        @work_package = work_package
        @project = project
        @type = type
        @area = area
      end

      def description?
        area == :work_package_description
      end

      def comments?
        area == :work_package_comments
      end

      def work_package_area?
        description? || comments?
      end

      def ids
        if work_package
          { work_package_id: work_package.id, **(comments? ? { area: COMMENTS } : {}) }
        elsif project
          { project_id: project.id, type_id: type.id }
        else
          {}
        end
      end

      def type_variant
        return @type_variant if defined?(@type_variant)

        @type_variant = resolve_type_variant
      end

      def template
        return @template if defined?(@template)

        @template = type_variant&.default_work_package_description.presence
      end

      private

      def resolve_type_variant
        return work_package.type_variant if work_package
        return project.type_variant(type) if project && type

        nil
      end
    end
  end
end
