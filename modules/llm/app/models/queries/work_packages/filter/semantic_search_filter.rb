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

class Queries::WorkPackages::Filter::SemanticSearchFilter <
  Queries::WorkPackages::Filter::WorkPackageFilter
  EXACT_SEARCH_CANDIDATE_FLOOR = 10_000

  delegate :available?, to: "Llm::WorkPackages::SemanticSearch"

  def type
    :search
  end

  def human_name
    I18n.t("label_search_by_meaning")
  end

  def where
    return "1=0" if vector.nil?

    ids = nearest_work_package_ids
    return "1=0" if ids.empty?

    "#{WorkPackage.table_name}.id IN (#{ids.join(',')})"
  end

  protected

  def validate_values
    super

    return unless errors.empty?
    return if values.first.blank?
    return unless Llm::WorkPackages::SemanticSearch.available?

    errors.add(:values, :semantic_search_unavailable) if vector.nil?
  end

  private

  def vector
    Llm::WorkPackages::SemanticSearch.query_vector(values.first)
  end

  def semantic_index_id
    Llm::WorkPackages::SemanticSearch.active_semantic_index&.id
  end

  # Cached for correct pagination, the total count must come from the same search as the page.
  # As we run this multiple times, Postgres can decide differently on whether to use the HNSW index
  # which could give us different results and counts.
  def nearest_work_package_ids
    candidates = candidate_work_packages

    RequestStore.fetch([:semantic_search_work_package_ids, semantic_index_id, vector, candidates.to_sql]) do
      exact = exact_search?(candidates)
      sql = WorkPackageEmbedding.work_package_ids_within_search_distance_sql(vector,
                                                                             semantic_index_id:,
                                                                             work_packages: candidates,
                                                                             limit: search_limit,
                                                                             exact:)
      if exact
        WorkPackageEmbedding.connection.select_values(sql)
      else
        WorkPackageEmbedding.with_iterative_index_scan { WorkPackageEmbedding.connection.select_values(sql) }
      end
    end
  end

  # With restrictive filters, the iterative scan would hit hnsw.max_scan_tuples and miss work packages.
  def exact_search?(candidates)
    cap = exact_search_candidate_cap
    capped = candidates.reorder(nil).select(:id).limit(cap).to_sql

    WorkPackageEmbedding.connection.select_value("SELECT count(*) FROM (#{capped}) capped").to_i < cap
  end

  def exact_search_candidate_cap
    [EXACT_SEARCH_CANDIDATE_FLOOR,
     WorkPackageEmbedding.estimated_count * search_limit / WorkPackageEmbedding::HNSW_MAX_SCAN_TUPLES].max
  end

  # Mirrors how Query::Results combines the filters, so that the LIMIT of the nearest
  # neighbor search is filled with work packages the rest of the query keeps.
  def candidate_work_packages(filters = other_filters)
    scope = WorkPackage
              .visible
              .left_outer_joins(([:project] + filters.map(&:includes)).flatten.compact.uniq)
              .joins(filters.map(&:joins).flatten.compact)
              .where(statement(filters))

    filters.inject(scope) { |candidates, filter| filter.apply_to(candidates) }
  end

  def statement(filters)
    filters.map { "(#{it.where})" }.compact_blank.join(" AND ")
  end

  # Historic queries match the filters against past states, the candidates are current ones.
  def other_filters
    return [] if context.nil? || context.historic?

    context.statement_filters.grep_v(self.class)
  end

  def search_limit
    WorkPackageEmbedding::SEARCH_LIMIT
  end
end
