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

# Including filters provide #query_vector.
module Queries::WorkPackages::Filter::SemanticSearchMixin
  EXACT_SEARCH_CANDIDATE_FLOOR = 10_000

  def available?
    OpenProject::FeatureDecisions.semantic_search_active?
  end

  def semantic_work_package_ids
    semantic_distances.keys
  end

  def semantic_distances
    vector = query_vector
    return {} if vector.nil?

    nearest_distances(vector)
  end

  def semantic_where
    ids = semantic_work_package_ids
    return "1=0" if ids.empty?

    WorkPackage.sanitize_sql_array(["#{WorkPackage.table_name}.id IN (?)", ids])
  end

  private

  # Cached for correct pagination, the total count must come from the same search as the page.
  # As we run this multiple times, Postgres can decide differently on whether to use the HNSW index
  # which could give us different results and counts.
  # Keyed on the query object and its embedding rather than the candidate SQL, because the API reads
  # the distance of every element of a page and building the candidates fires queries for filters such
  # as the ancestor one.
  # rubocop:disable-next Metrics/AbcSize
  def nearest_distances(vector)
    slot = Llm::WorkPackages::SemanticSearch.active_semantic_index.slot

    RequestStore.fetch([:semantic_search_distances, context, slot, vector]) do
      candidates = candidate_work_packages.where(Llm::WorkPackages::EmbeddableText::SEARCHABLE_SQL)
      exact = exact_search?(candidates, slot)
      sql = WorkPackageEmbedding.work_package_ids_and_distances_within_search_distance_sql(vector,
                                                                                           slot:,
                                                                                           work_packages: candidates,
                                                                                           limit: search_limit,
                                                                                           exact:)
      WorkPackageEmbedding.with_search_timeout(search_timeout) do
        if exact
          WorkPackageEmbedding.connection.select_rows(sql)
        else
          WorkPackageEmbedding.with_iterative_index_scan { WorkPackageEmbedding.connection.select_rows(sql) }
        end
      end.to_h
    rescue ActiveRecord::QueryCanceled
      {}
    end
  end

  # With restrictive filters, the iterative scan would hit hnsw.max_scan_tuples and miss work packages.
  def exact_search?(candidates, slot)
    cap = exact_search_candidate_cap(slot)
    capped = candidates.reorder(nil).select(:id).limit(cap).to_sql

    WorkPackageEmbedding.connection.select_value("SELECT count(*) FROM (#{capped}) capped").to_i < cap
  end

  def exact_search_candidate_cap(slot)
    [EXACT_SEARCH_CANDIDATE_FLOOR,
     WorkPackageEmbedding.estimated_count(slot:) * search_limit / WorkPackageEmbedding::HNSW_MAX_SCAN_TUPLES].max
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

  def search_timeout
    WorkPackageEmbedding::SEARCH_TIMEOUT
  end
end
