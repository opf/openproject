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

module Projects
  class EnabledModulesContract < ModelContract
    validate :validate_permission
    validate :validate_modules_available

    protected

    def validate_model?
      false
    end

    def validate_permission
      errors.add :base, :error_unauthorized unless user.allowed_in_project?(:select_project_modules, model)
    end

    # Only the modules this change adds are checked. Projects still hold names of modules that
    # have since been removed, renamed or disabled, and those must not block unrelated edits. The
    # assignment has already been written by the time this runs, so the added records are the
    # ones that were new before it.
    def validate_modules_available
      available = OpenProject::AccessControl.available_project_modules.map(&:to_s)
      added = model.enabled_modules.select(&:previously_new_record?).map(&:name)

      (added - available).each { errors.add(:enabled_modules, :inclusion) }
    end
  end
end
