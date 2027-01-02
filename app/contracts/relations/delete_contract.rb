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

module Relations
  class DeleteContract < ::DeleteContract
    delete_permission -> {
      user.allowed_in_work_package?(:manage_work_package_relations, model.from) &&
        user.allowed_in_work_package?(:manage_work_package_relations, model.to)
    }

    # Override method to add more specific error
    def user_allowed
      unless authorized?
        errors.add :base, :error_not_deletable
      end
      if model.from&.sent_status_report? || model.to&.sent_status_report?
        errors.add :base, :readonly_status
      end
    end
  end
end
