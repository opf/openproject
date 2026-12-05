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

module ITSM
  class RequestForm < ApplicationRecord
    self.table_name = "itsm_request_forms"

    belongs_to :project
    belongs_to :type

    validates :name, presence: true, length: { maximum: 255 }
    validates :summary, :category, length: { maximum: 255 }
    validate :type_enabled_in_project

    scope :available, lambda {
      joins(:project).merge(Project.active)
                     .includes(:type, project: [:enabled_modules, { project_types: :variant }])
                     .order(:name, :id)
    }

    def available_to?(user)
      return false unless project.visible?(user) && portal_enabled_in_project?

      !user.logged? || user.allowed_in_project?(:add_work_packages, project)
    end

    def portal_variant
      project.project_types.find { |project_type| project_type.type_id == type_id }&.variant
    end

    def portal_configuration
      @portal_configuration ||= PortalConfiguration.for(portal_variant)
    end

    def collects?(field)
      return false if field == "location" && !ask_for_location?
      return false if field == "attachments" && !allow_attachments?

      portal_configuration.collects?(field)
    end

    private

    def portal_enabled_in_project?
      project.module_enabled?(:helpdesk) && project.module_enabled?(:work_package_tracking) && portal_configuration.enabled?
    end

    def type_enabled?
      project&.project_types&.any? { |project_type| project_type.type_id == type_id }
    end

    def type_enabled_in_project
      errors.add(:type, :invalid) unless type_enabled?
    end
  end
end
