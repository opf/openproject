# frozen_string_literal: true

#-- copyright
# OpenProject is an open source project management software.
# Copyright (C) the OpenProject GmbH
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License version 3.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module BasicData
  class StatusReportingTypeSeeder < Seeder
    self.needs = [BasicData::StatusSeeder, BasicData::DefaultFormConfigurationSeeder, BasicData::WorkflowSeeder]

    def seed_data!
      project_admin = seed_data.find_reference(:default_role_project_admin, default: nil)
      type = StatusReporting::InstallBuiltInTypeService.new(project_admin:).call
      return unless type

      seed_data.store_reference(:default_type_status_report, type)
      seed_data.store_reference(:default_status_report_draft, StatusReporting::Workflow.draft)
    end
  end
end
