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

module CostQuery::WorkPackageCategoryJoin
  JOIN_ALL = <<~SQL.squish
    LEFT OUTER JOIN work_package_categories
      ON work_package_categories.work_package_id = entries.entity_id
     AND entries.entity_type = 'WorkPackage'
  SQL

  # With the feature off a work package is single-category, so the join is
  # narrowed to the lowest-id category (what categories.first reads).
  JOIN_SINGLE_CATEGORY = <<~SQL.squish
    #{JOIN_ALL}
     AND work_package_categories.category_id = (
           SELECT MIN(lowest_category.category_id)
           FROM work_package_categories lowest_category
           WHERE lowest_category.work_package_id = entries.entity_id
         )
  SQL

  def self.sql
    Setting::WorkPackageMultipleCategories.active? ? JOIN_ALL : JOIN_SINGLE_CATEGORY
  end
end
