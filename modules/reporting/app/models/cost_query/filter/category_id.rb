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

class CostQuery::Filter::CategoryId < Report::Filter::Base
  use :null_operators
  db_field "work_package_categories.category_id"
  applies_for :label_work_package_attributes

  def self.table_joins
    [[CostQuery::WorkPackageCategoryJoin.sql]]
  end

  def self.label
    WorkPackage.human_attribute_name(Setting::WorkPackageMultipleCategories.active? ? :categories : :category)
  end

  def self.available_values(**)
    Category
      .where(project_id: Project.visible.map(&:id))
      .map { |c| ["#{c.project.name} - #{c.name} ", c.id] }
      .sort_by { |a| a.first.to_s + a.second.to_s }
  end

  def apply_operator_to(query)
    return super unless excluding_categories?

    category_ids = sql_query_values(operator.arity).compact
    return super if category_ids.empty?

    query.where(sql_excluding_categories(category_ids))
  end

  private

  def excluding_categories?
    Setting::WorkPackageMultipleCategories.active? && operator.to_s == "!"
  end

  # Excluding a category has to hide the work package entirely, even when it has other categories.
  def sql_excluding_categories(category_ids)
    <<~SQL.squish
      NOT EXISTS (
        SELECT 1 FROM work_package_categories excluded
        WHERE excluded.work_package_id = entries.entity_id
          AND entries.entity_type = 'WorkPackage'
          AND excluded.category_id IN #{collection(*category_ids)}
      )
    SQL
  end
end
