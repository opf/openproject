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

class Queries::WorkPackages::Selects::HybridScoreSelect < Queries::WorkPackages::Selects::WorkPackageSelect
  # Postgres reads a bare integer in ORDER BY as a column position.
  NO_SCORE_SQL = "CASE WHEN 1 = 0 THEN 1 ELSE 0 END"

  def self.instances(_context = nil)
    new :hybrid_score,
        default_order: "desc",
        displayable: false,
        sortable: ->(query = nil) { rrf_order_sql(query) }
  end

  def self.rrf_order_sql(query)
    filter = query&.filters&.find { |f| f.field.to_s == "hybrid_search" }
    return NO_SCORE_SQL if filter.nil? || filter.search_term.blank?

    table = WorkPackage.table_name
    [rank_score_sql(filter.ranked_work_package_ids), "#{table}.updated_at", "#{table}.id"]
  end

  def self.rank_score_sql(ids)
    return NO_SCORE_SQL if ids.empty?

    WorkPackage.sanitize_sql_array(
      ["COALESCE(array_position(ARRAY[?]::bigint[], #{WorkPackage.table_name}.id::bigint), 0)", ids.reverse]
    )
  end
  private_class_method :rank_score_sql
end
