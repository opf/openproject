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
  class RunReceiveAutomationsService
    def initialize(user:)
      @user = user
    end

    def call(work_package:, created:)
      return work_package unless EnterpriseToken.allows_to?(:custom_actions) &&
                                 work_package.project.module_enabled?(:status_reporting)

      automations(created).each do |automation|
        next if automation.sends_status_report? || !automation.conditions_fulfilled?(work_package, user)

        apply(automation, work_package)
      end

      work_package
    end

    private

    attr_reader :user

    def automations(created)
      trigger = if created
                  Automations::Triggers::StatusReportReceived
                else
                  Automations::Triggers::StatusReportUpdated
                end

      Automation.with_trigger(trigger)
                .includes(:actions, :status_conditions, :role_conditions, :type_conditions, :project_conditions)
                .order_by_position
                .order(:id)
    end

    def apply(automation, work_package)
      WorkPackage.transaction(requires_new: true) do
        result = Automations::UpdateWorkPackageService.new(action: automation, user:).call(work_package:)
        next if result.success?

        log_failure(automation, work_package, result.message)
        raise ActiveRecord::Rollback
      end
    rescue StandardError => e
      log_failure(automation, work_package, e.full_message)
    ensure
      work_package.reload
    end

    def log_failure(automation, work_package, message)
      Rails.logger.warn { "Status report automation #{automation.id} failed for work package #{work_package.id}: #{message}" }
    end
  end
end
