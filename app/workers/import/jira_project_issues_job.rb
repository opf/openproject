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
  module JiraProjectIssuesJob
    def progress
      jira_import = Import::JiraImport.find(arguments[0])
      cursor = jira_import.get_job_cursor(self)
      if cursor.present?
        issues = issues_to_process(jira_import, arguments[1])
        total = issues.count
        current = issues.where(id: ..cursor).count
        percentage = (current.to_f / total * 100).round(2)
        { current:, total:, percentage: }
      else
        { current: 0, total: 0, percentage: 0 }
      end
    end

    private

    # Jobs that only process some of the issues narrow this down, so progress counts the same ones.
    def issues_to_process(jira_import, jira_project_id)
      Import::JiraIssue.where(jira_import:, jira_project_id:)
    end

    def create_members(project, users)
      raise "#{self.class} must set @system_user and @project_role to create members" unless @system_user && @project_role

      Array(users).each do |user|
        # Jira omits the author on entities left by anonymous, application or purged accounts,
        # and DeletedUser stands in for a Jira account that was not imported.
        next if user.nil? || user.is_a?(DeletedUser)

        # A repeated attempt leaves an unsaved Member on the user, who is cached for the whole job.
        create_member(project, user) if member_user_ids.add?(user.id)
      end
    end

    def create_member(project, user)
      service_call = Members::CreateService
                       .new(user: @system_user, contract_class: EmptyContract)
                       .call(
                         project:,
                         roles: [@project_role],
                         user_id: user.id,
                         principal: user
                       )
      handle_member_creation_failure(service_call) if service_call.failure?
    end

    def member_user_ids
      @member_user_ids ||= Set.new
    end

    def handle_member_creation_failure(service_call)
      return if service_call.errors.any? { |error| error.type == :taken }

      raise service_call.message
    end

    def find_user(jira_user_key)
      return if jira_user_key.blank?

      find_imported_user(jira_user_key) || deleted_user(jira_user_key)
    end

    def find_imported_user(jira_user_key)
      return if jira_user_key.blank?

      imported_users_by_key[jira_user_key]
    end

    def imported_users_by_key
      @imported_users_by_key ||= Hash.new do |cache, jira_user_key|
        cache[jira_user_key] = with_log_context(jira_object_type: "user", jira_object_id_or_name: jira_user_key) do
          jira_user = Import::JiraUser.find_by(origin_id: jira_user_key, jira_import: @jira_import)
          @jira_import.find_op_leg!(jira_user) if jira_user
        end
      end
    end

    def deleted_user(jira_user_key)
      deleted_users_by_key[jira_user_key]
    end

    def deleted_users_by_key
      @deleted_users_by_key ||= Hash.new do |cache, jira_user_key|
        cache[jira_user_key] = with_log_context(jira_object_type: "user", jira_object_id_or_name: jira_user_key) do
          Rails.logger.warn "Import::JiraUser with jira_user_key #{jira_user_key} not found! Using DeletedUser instead."
          DeletedUser.first
        end
      end
    end
  end
end
