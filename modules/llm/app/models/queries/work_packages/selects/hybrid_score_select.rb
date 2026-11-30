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

# Orders work packages matched by the hybrid search filter by their reciprocal rank
# fusion (RRF) score: each work package's rank in the text-based result list (by
# recency) and in the semantic result list (by vector distance) contributes
# weight / (RRF_K + rank). Work packages matched by both lists get both terms.
# Higher score sorts first ("desc").
#
# The ranks are window functions of the query's own rows, which Postgres evaluates
# after WHERE and before LIMIT/OFFSET: they count only the work packages that pass
# visibility and all other filters, consistently across pages.
#
# When the query cannot be embedded (feature flag off, no active index, embedding
# request failed), the semantic term is 0, so the order degrades to the plain text
# ranking.
class Queries::WorkPackages::Selects::HybridScoreSelect < Queries::WorkPackages::Selects::WorkPackageSelect
  RRF_K = 60
  TEXT_WEIGHT = 2.0
  SEMANTIC_WEIGHT = 1.0

  # Constant fallback (always evaluates to 0, i.e. "no score"). Deliberately a CASE
  # expression, not a bare integer literal — Postgres treats a bare integer in ORDER BY
  # as a positional column reference, which a literal like "0" would trigger.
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

    "#{text_score_sql(filter)} + #{semantic_score_sql(filter)}"
  end

  def self.text_score_sql(filter)
    table = WorkPackage.table_name
    rrf_term_sql(weight: TEXT_WEIGHT,
                 matches: "(#{filter.text_where})",
                 rank_order: "#{table}.updated_at DESC, #{table}.id DESC")
  end

  def self.semantic_score_sql(filter)
    ids = filter.semantic_work_package_ids
    return "0" if ids.empty?

    table = WorkPackage.table_name
    rrf_term_sql(weight: SEMANTIC_WEIGHT,
                 matches: "#{table}.id IN (#{ids.join(',')})",
                 rank_order: "array_position(ARRAY[#{ids.join(',')}]::bigint[], #{table}.id::bigint)")
  end

  # Partitioning by the match condition numbers the matching rows among themselves.
  # Conditions can evaluate to NULL (e.g. ILIKE on a NULL column),
  # which has to count as no match.
  def self.rrf_term_sql(weight:, matches:, rank_order:)
    matches = "COALESCE(#{matches}, FALSE)"
    rank = "ROW_NUMBER() OVER (PARTITION BY #{matches} ORDER BY #{rank_order})"

    "CASE WHEN #{matches} THEN #{weight} / (#{RRF_K} + #{rank}) ELSE 0 END"
  end
  private_class_method :text_score_sql, :semantic_score_sql, :rrf_term_sql
end
