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

module Import
  class JiraCreateTypesJob < ApplicationJob
    include Import::JiraJobLogging

    self.jira_object_type = "issueType"

    def text
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title")
    end

    def perform(jira_import_id)
      @jira_import = Import::JiraImport.find(jira_import_id)

      used_issue_types.each do |origin_id, name|
        with_log_context(jira_object_id_or_name: name) do
          type = find_or_create_type(origin_id, name)
          ensure_project_variants_allowed(type)
        end
      end
    end

    private

    def used_issue_types
      Import::JiraIssue
        .where(jira_import_id: @jira_import.id)
        .distinct
        .pluck(Arel.sql("payload #>> '{fields,issuetype,id}'"), Arel.sql("payload #>> '{fields,issuetype,name}'"))
        .sort_by { |origin_id, _name| origin_id.to_i }
    end

    def find_or_create_type(origin_id, name)
      jira_leg = Import::JiraIssueType.find_by!(origin_id:, jira_import_id: @jira_import.id)

      @jira_import.find_or_create_op_leg_by_name(Type, name, jira_leg:) do
        create_type(name)
      end
    end

    def create_type(name)
      raise no_default_status_error(name) unless default_status_id

      service_call = WorkPackageTypes::CreateService.new(user: User.system).call(name:, default_status_id:)
      raise service_call.message unless service_call.success?

      service_call.result
    end

    def default_status_id
      @default_status_id ||= begin
        imported = @jira_import.op_legs(Status).where(is_readonly: false)
        (imported.to_do.first || imported.first)&.id
      end
    end

    def no_default_status_error(type)
      statuses = @jira_import.op_legs(Status).order(:position).map { "\"#{it.name}\"" }.join(", ")
      I18n.t("admin.jira.run.readonly_statuses_only", type:, statuses:)
    end

    def ensure_project_variants_allowed(type)
      return if type.allow_project_variants?

      raise I18n.t("admin.jira.run.project_variants_not_allowed", type: type.name)
    end
  end
end
