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

module Sprints::Scopes::OrderByActivity
  extend ActiveSupport::Concern

  class_methods do
    def order_by_activity
      order(activity(arel_table[:started_at], arel_table[:completed_at]).asc).order_by_date
    end

    def order_by_activity_in(project)
      order(activity(*started_and_completed_at_in(project)).asc).order_by_date_in(project)
    end

    private

    def activity(started_at, completed_at)
      Arel::Nodes::Case.new
        .when(completed_at.not_eq(nil)).then(2)
        .when(started_at.not_eq(nil)).then(0)
        .else(1)
    end
  end
end
