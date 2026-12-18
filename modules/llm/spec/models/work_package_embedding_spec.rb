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

require "spec_helper"
require_module_spec_helper

RSpec.describe WorkPackageEmbedding do
  describe ".vector_literal" do
    it "converts an array of numbers to the string representation of a vector" do
      literal = described_class.vector_literal(Array.new(described_class::DIMENSIONS, 0.1))

      expect(JSON.parse(literal)).to all(eq(0.1))
    end

    it "formats the vector as a pgvector literal zero-padded to the column width" do
      padding = Array.new(described_class::DIMENSIONS - 3, "0.0")
      values = ["1.0", "0.5", "-2.0", *padding].join(",")
      expected = "[#{values}]"

      expect(described_class.vector_literal([1, 0.5, -2])).to eq(expected)
    end

    it "raises on vectors wider than the column" do
      expect { described_class.vector_literal(Array.new(described_class::DIMENSIONS + 1, 0.1)) }
        .to raise_error(ArgumentError)
    end

    it "raises on non-numeric values" do
      expect { described_class.vector_literal(["0.1); DROP TABLE work_packages; --"]) }
        .to raise_error(ArgumentError)
    end
  end

  it "stores embeddings narrower than the column" do
    semantic_index = create(:semantic_index)
    create(:work_package_embedding, semantic_index:, embedding: [0.1, 0.2, 0.3])
    create(:work_package_embedding, semantic_index:, embedding: Array.new(1536, 0.1))

    expect(described_class.for_slot(semantic_index.slot).count).to eq(2)
  end

  describe ".for_slot" do
    it "stores the embeddings of a slot in its own table" do
      create(:work_package_embedding, semantic_index: create(:semantic_index, slot: 2))

      expect([1, 2, 3].map { described_class.for_slot(it).count }).to eq([0, 1, 0])
    end

    it "rejects slots without a table" do
      expect { described_class.for_slot(6) }.to raise_error(KeyError)
    end
  end

  describe ".clear_slot" do
    it "deletes the embeddings of the slot only" do
      create(:work_package_embedding, semantic_index: create(:semantic_index, slot: 1))
      create(:work_package_embedding, semantic_index: create(:semantic_index, slot: 2))

      described_class.clear_slot(1)

      expect([1, 2].map { described_class.for_slot(it).count }).to eq([0, 1])
    end
  end

  it "stores a missing embedding as NULL" do
    embedding = create(:work_package_embedding, embedding: nil)

    expect(embedding.reload.embedding).to be_nil
  end

  describe ".work_package_ids_and_distances_within_search_distance_sql" do
    let(:semantic_index) { create(:semantic_index) }
    let(:vector) { described_class.vector_literal([0.1, 0.2, 0.3]) }

    let(:sql) do
      described_class.work_package_ids_and_distances_within_search_distance_sql(vector,
                                                                                slot: semantic_index.slot,
                                                                                work_packages: WorkPackage.all,
                                                                                limit: 10)
    end

    it "applies the distance threshold outside the ORDER BY distance + LIMIT query that uses the HNSW index" do
      expect(sql).to match(/AS MATERIALIZED \(.*ORDER BY distance LIMIT 10\) SELECT .* WHERE distance < /)
    end

    it "sorts the nearest work packages strictly by distance" do
      expect(sql).to end_with("ORDER BY distance + 0")
    end

    it "searches the table of the slot" do
      expect(sql).to include("FROM \"work_package_embeddings_#{semantic_index.slot}\"")
    end

    context "when searching exactly" do
      let(:sql) do
        described_class.work_package_ids_and_distances_within_search_distance_sql(vector,
                                                                                  slot: semantic_index.slot,
                                                                                  work_packages: WorkPackage.all,
                                                                                  limit: 10,
                                                                                  exact: true)
      end

      it "sorts the nearest work packages by an expression the HNSW index cannot serve" do
        expect(sql).to match(/AS MATERIALIZED \(.*ORDER BY \(embedding <=> '\[.*\]'\) \+ 0 LIMIT 10\)/)
      end

      it "finds the work packages within the search distance and reports their distance" do
        near = create(:work_package_embedding, semantic_index:, embedding: [0.1, 0.2, 0.3])
        create(:work_package_embedding, semantic_index:, embedding: [-0.1, -0.2, -0.3])

        id, distance = described_class.connection.select_rows(sql).sole

        expect(id).to eq(near.work_package_id)
        expect(distance).to be_within(0.001).of(0.0)
      end
    end
  end

  describe ".with_iterative_index_scan" do
    it "scans the HNSW index iteratively within the block" do
      setting = described_class.with_iterative_index_scan do
        described_class.connection.select_value("SHOW hnsw.iterative_scan")
      end

      expect(setting).to eq("relaxed_order")
    end
  end

  describe ".with_search_timeout" do
    def statement_timeout
      described_class.connection.select_value("SHOW statement_timeout")
    end

    it "cancels queries running longer than the search timeout" do
      stub_const("#{described_class}::SEARCH_TIMEOUT", 0.05.seconds)

      expect do
        described_class.with_search_timeout { described_class.connection.execute("SELECT pg_sleep(1)") }
      end.to raise_error(ActiveRecord::QueryCanceled)
    end

    it "leaves the enclosing transaction and its statement timeout as they were" do
      stub_const("#{described_class}::SEARCH_TIMEOUT", 0.05.seconds)
      timeout_before = statement_timeout

      expect(described_class.with_search_timeout { statement_timeout }).to eq("50ms")
      expect(statement_timeout).to eq(timeout_before)

      expect do
        described_class.with_search_timeout { described_class.connection.execute("SELECT pg_sleep(1)") }
      end.to raise_error(ActiveRecord::QueryCanceled)
      expect(statement_timeout).to eq(timeout_before)
    end
  end
end
