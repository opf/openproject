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

# WorkPackage.allowed_to, decided per journal: against the journal's own project_id, so that
# moving a work package between projects neither reveals nor hides earlier values. A share
# carries no validity period and so grants every journal of the work package.
module Journal::WorkPackageJournals::Scopes
  module AllowedTo
    extend ActiveSupport::Concern
    include WorkPackages::Scopes::AllowedTo

    class_methods do
      private

      def allowed_to_with_work_package_id = joins(:journal)

      def allowed_to_work_package_id = Journal.arel_table[:journable_id]

      # Unlike for work packages, which are checked against their current project.
      def admin_allowed_to(user, permissions) = anonymous_allowed_to(user, permissions)
    end
  end
end
