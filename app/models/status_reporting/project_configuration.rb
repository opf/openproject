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

module StatusReporting
  class ProjectConfiguration
    FORMAT = "openproject-project-configuration"
    VERSION = "0.1"

    class Unauthorized < StandardError; end

    def initialize(project, current_user:)
      @project = project
      @current_user = current_user
    end

    def export
      authorize!

      {
        format: FORMAT,
        formatVersion: VERSION,
        source: { system: "OpenProject", namespace: "urn:uuid:#{Setting.installation_uuid}" },
        project: project_attributes.merge(configuration)
      }
    end

    def configuration
      {
        parentIdentifier: project.parent&.identifier,
        enabledModules: project.enabled_module_names.sort,
        fields: project_fields,
        types: type_configurations
      }
    end

    private

    attr_reader :project, :current_user

    def authorize!
      raise Unauthorized unless current_user.allowed_in_project?(:edit_project, project)
      raise Unauthorized if project.parent && !current_user.allowed_in_project?(:view_project, project.parent)
    end

    def project_attributes
      {
        id: project.id.to_s,
        identifier: project.identifier,
        name: project.name,
        description: project.description,
        status: project.status_code,
        statusDescription: project.status_explanation,
        progressPercent: project.progress_percent
      }
    end

    def type_configurations
      assignments = project.project_types.includes(:type, :variant)
      configurations = assignments.map { |assignment| VariantConfiguration.new(assignment.variant, current_user:).export }
      configurations.sort_by { |definition| definition.fetch(:type) }
    end

    def project_fields
      fields = project.project_custom_fields.visible(current_user, project:)
      fields.map { |field| VariantConfiguration.field_reference(field) }
            .sort_by { |reference| reference.values_at(:name, :fieldType) }
    end
  end
end
