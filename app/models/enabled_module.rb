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

class EnabledModule < ApplicationRecord
  belongs_to :project

  validates :name,
            presence: true,
            uniqueness: { scope: :project_id, case_sensitive: true }

  after_create :module_enabled

  private

  # after_create callback used to do things when a module is enabled
  def module_enabled
    if name == "repository" && project&.repository.nil? && Setting.repositories_automatic_managed_vendor.present?
      create_managed_repository
    end
    assign_status_report_type if name == "status_reporting"

    OpenProject::Notifications.send(OpenProject::Events::MODULE_ENABLED, enabled_module: self)
  end

  def assign_status_report_type
    type = Type.status_report
    return unless type
    return if project.project_types.any? { |assignment| assignment.type_id == type.id }

    project.project_types.create!(type:)
  end

  def create_managed_repository
    params = {
      scm_vendor: Setting.repositories_automatic_managed_vendor,
      scm_type: Repository.managed_type
    }

    service = SCM::RepositoryFactoryService.new(project, ActionController::Parameters.new(params))
    service.build_and_save
  end
end
