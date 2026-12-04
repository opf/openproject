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

class WorkPackageEmbedding < ApplicationRecord
  self.abstract_class = true

  DIMENSIONS = 4000
  MAX_SEARCH_DISTANCE = 0.5
  SEARCH_LIMIT = 40
  # pgvector's default for hnsw.max_scan_tuples
  HNSW_MAX_SCAN_TUPLES = 20_000
  SEARCH_TIMEOUT = 5.seconds

  belongs_to :semantic_index
  belongs_to :work_package

  SLOT_CLASSES = SemanticIndex::SLOTS.index_with do |slot|
    const_set(:"Slot#{slot}", Class.new(self) { self.table_name = "work_package_embeddings_#{slot}" })
  end.freeze

  def self.for_slot(slot) = SLOT_CLASSES.fetch(slot)

  def self.for_semantic_index(semantic_index) = for_slot(semantic_index.slot).where(semantic_index:)

  def self.clear_slot(slot)
    connection.truncate(for_slot(slot).table_name)
  end

  def self.vector_literal(vector)
    values = Array(vector).map { Float(it) }
    if values.size > DIMENSIONS
      raise ArgumentError, "Embedding has #{values.size} dimensions, at most #{DIMENSIONS} are supported"
    end

    padded = values + Array.new(DIMENSIONS - values.size, 0.0)
    "[#{padded.join(',')}]"
  end

  def embedding=(vector)
    self[:embedding] = vector.nil? ? nil : self.class.vector_literal(vector)
  end

  # The distance threshold must stay outside the materialized CTE: inside it, the
  # hnsw.iterative_scan setting would keep scanning (up to hnsw.max_scan_tuples)
  # whenever fewer than :limit embeddings are within the threshold. Postgres 17+ skips the
  # outer sort that restores the order relaxed_order gives up unless it sorts by distance + 0.
  # (see: https://github.com/pgvector/pgvector#iterative-index-scans)
  # Additionally, moving the distance threshold outside the CTE helps the query planner.
  # (see: https://github.com/pgvector/pgvector/issues/1032)
  # The + 0 of an exact search keeps the planner from using the HNSW index.
  def self.work_package_ids_within_search_distance_sql(vector_literal, slot:, work_packages:,
                                                       limit: SEARCH_LIMIT, exact: false)
    distance = sanitize_sql_array(["embedding <=> ?", vector_literal])
    nearest = for_slot(slot)
                .where(work_package_id: work_packages.select(:id))
                .select(:work_package_id, "#{distance} AS distance")
                .order(Arel.sql(exact ? "(#{distance}) + 0" : "distance"))
                .limit(limit.to_i)

    "WITH nearest AS MATERIALIZED (#{nearest.to_sql}) " \
      "SELECT work_package_id FROM nearest " \
      "WHERE distance < #{MAX_SEARCH_DISTANCE} " \
      "ORDER BY distance + 0"
  end

  def self.with_iterative_index_scan
    transaction do
      connection.execute("SET LOCAL hnsw.iterative_scan = 'relaxed_order'")
      yield
    end
  end

  def self.estimated_count(slot:)
    connection.select_value(<<~SQL.squish).to_i
      SELECT reltuples::bigint FROM pg_class WHERE oid = to_regclass(#{connection.quote(for_slot(slot).table_name)})
    SQL
  end

  # A savepoint, so that a canceled query leaves the enclosing transaction usable.
  def self.with_search_timeout
    transaction(requires_new: true) do
      connection.execute("SET LOCAL statement_timeout = #{SEARCH_TIMEOUT.in_milliseconds.to_i}")
      result = yield
      # SET LOCAL outlasts the savepoint.
      connection.execute("SET LOCAL statement_timeout TO DEFAULT")
      result
    end
  end

  def self.distance_to_work_package_sql(vector_literal, slot:)
    table_name = for_slot(slot).table_name

    sanitize_sql_array([<<~SQL.squish, { vector_literal: }])
      (SELECT embedding <=> :vector_literal FROM #{table_name}
       WHERE #{table_name}.work_package_id = #{WorkPackage.table_name}.id)
    SQL
  end
end
