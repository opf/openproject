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

# Base for actions that delegate to an existing work package service. The service
# keeps its own `applicable?` guard, so #perform re-checks before running.
class Automations::Actions::WorkPackageServiceAction < Automations::Actions::Base
  # The backing service handles a single work package, so this action applies it to
  # each work package in the set. An aggregate action would consume the whole set.
  def perform(context)
    changes = context.changes

    context.work_packages.each do |work_package|
      next unless service_class.applicable?(work_package:, changes:)

      service_class.new(current_user: context.actor, work_package:).call!(changes:)
    end
  end

  def service_class
    raise SubclassResponsibilityError
  end
end
