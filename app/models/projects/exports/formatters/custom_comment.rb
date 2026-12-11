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

module Projects::Exports
  module Formatters
    # A project export formats the same comment column for every exported project. The custom field is
    # therefore looked up once, and each project is checked against data the exporter has preloaded,
    # instead of loading the project's available custom fields for every row.
    class CustomComment < ::Exports::Formatters::CustomComment
      private

      def find_custom_field(project)
        custom_field if available_for?(project)
      end

      def custom_field
        return @custom_field if defined?(@custom_field)

        id = attribute.to_s.delete_prefix("cfc_")
        @custom_field = ::Queries::Projects::CustomFieldContext.find_custom_field(id)
      end

      def available_for?(project)
        custom_field.present? &&
          project.enabled_custom_field_ids.include?(custom_field.id) &&
          visible_in?(project)
      end

      # The same rule as ProjectCustomField#visible?, answered for all projects with one query
      # instead of one permission lookup per project.
      def visible_in?(project)
        User.current.admin? || (!custom_field.admin_only? && viewable_project_ids.include?(project.id))
      end

      def viewable_project_ids
        @viewable_project_ids ||= Project.allowed_to(User.current, :view_project_attributes).pluck(:id).to_set
      end
    end
  end
end
