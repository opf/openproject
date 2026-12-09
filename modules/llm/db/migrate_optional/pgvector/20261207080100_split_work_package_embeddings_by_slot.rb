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

class SplitWorkPackageEmbeddingsBySlot < ActiveRecord::Migration[8.1]
  SLOTS = (1..5)

  def up
    SLOTS.each do |slot|
      table = :"work_package_embeddings_#{slot}"

      create_table table do |t|
        t.references :work_package, null: false, index: { unique: true }, foreign_key: { on_delete: :cascade }
        t.references :semantic_index, null: false, foreign_key: { on_delete: :cascade }
        t.column :embedding, "halfvec(4000)"
        t.datetime :work_package_updated_at, null: false
        t.string :embedded_text_digest, limit: 32
        t.datetime :failed_at
        t.timestamps null: false
      end

      execute <<~SQL.squish
        INSERT INTO #{table} (work_package_id, semantic_index_id, embedding, work_package_updated_at,
                              embedded_text_digest, failed_at, created_at, updated_at)
        SELECT embeddings.work_package_id, embeddings.semantic_index_id, embeddings.embedding,
               embeddings.work_package_updated_at, embeddings.embedded_text_digest, embeddings.failed_at,
               embeddings.created_at, embeddings.updated_at
        FROM work_package_embeddings embeddings
        INNER JOIN semantic_indexes ON semantic_indexes.id = embeddings.semantic_index_id
        WHERE semantic_indexes.slot = #{slot}
      SQL

      add_index table, :embedding, using: :hnsw, opclass: :halfvec_cosine_ops
    end

    drop_table :work_package_embeddings
  end

  def down
    create_table :work_package_embeddings do |t|
      t.references :work_package, null: false, index: true, foreign_key: { on_delete: :cascade }
      t.references :semantic_index, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.column :embedding, "halfvec(4000)"
      t.datetime :work_package_updated_at, null: false
      t.string :embedded_text_digest, limit: 32
      t.datetime :failed_at
      t.timestamps null: false
    end

    SLOTS.each do |slot|
      execute <<~SQL.squish
        INSERT INTO work_package_embeddings (work_package_id, semantic_index_id, embedding, work_package_updated_at,
                                             embedded_text_digest, failed_at, created_at, updated_at)
        SELECT work_package_id, semantic_index_id, embedding, work_package_updated_at,
               embedded_text_digest, failed_at, created_at, updated_at
        FROM work_package_embeddings_#{slot}
      SQL

      drop_table :"work_package_embeddings_#{slot}"
    end

    add_index :work_package_embeddings, :embedding, using: :hnsw, opclass: :halfvec_cosine_ops
    add_index :work_package_embeddings, %i[semantic_index_id work_package_id], unique: true
  end
end
