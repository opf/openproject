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

RSpec.describe Queries::WorkPackages::Filter::SemanticTypeaheadFilter do
  let(:instance) { described_class.create!(name: :semantic_typeahead, operator: "**", values: ["login problems"]) }
  let(:sql_builder) { :work_package_ids_and_distances_within_search_distance_sql }

  shared_let(:close) { create(:work_package, subject: "Login problems handbook") }
  # No textual overlap with the query: only its embedding can match.
  shared_let(:semantic_only) { create(:work_package, subject: "Users cannot sign in") }
  shared_let(:far) { create(:work_package, subject: "Login problems guide") }
  shared_let(:unrelated) { create(:work_package, subject: "Quarterly roadmap planning") }

  shared_let(:semantic_index) { create(:semantic_index) }

  shared_let(:active_semantic_index) do
    create(:llm_feature_binding, llm_connection: create(:llm_connection), feature_key: "semantic_search",
                                 semantic_index:)
  end

  shared_let(:embeddings) do
    active_semantic_index
    create(:work_package_embedding, work_package: close, semantic_index:, embedding: [0.1, 0.2, 0.3])
    create(:work_package_embedding, work_package: semantic_only, semantic_index:, embedding: [0.2, 0.2, 0.2])
    create(:work_package_embedding, work_package: far, semantic_index:, embedding: [-0.1, -0.2, -0.3])
    # A similar embedding from another index must not match.
    create(:work_package_embedding, work_package: unrelated, embedding: [0.1, 0.2, 0.3])
  end

  before do
    allow(Llm::WorkPackages::SemanticSearch).to receive(:query_vector)
      .with("login problems", timeout: described_class::QUERY_EMBEDDING_TIMEOUT)
      .and_return(WorkPackageEmbedding.vector_literal([0.1, 0.2, 0.3]))
  end

  describe "#where" do
    before { login_as(create(:admin)) }

    it "matches only the work packages within search distance, regardless of text" do
      expect(WorkPackage.where(instance.where)).to contain_exactly(close, semantic_only)
    end

    it "skips work packages whose subject and description are too short to search" do
      too_short = create(:work_package, subject: "Login", description: "fail")
      long_enough = create(:work_package, subject: "Login", description: "failed")
      create(:work_package_embedding, work_package: too_short, semantic_index:, embedding: [0.1, 0.2, 0.3])
      create(:work_package_embedding, work_package: long_enough, semantic_index:, embedding: [0.1, 0.2, 0.3])

      expect(WorkPackage.where(instance.where)).to contain_exactly(close, semantic_only, long_enough)
    end

    it "limits the search to the time the search bar waits" do
      allow(WorkPackageEmbedding).to receive(:with_search_timeout).and_call_original

      instance.where

      expect(WorkPackageEmbedding).to have_received(:with_search_timeout).with(described_class::SEARCH_TIMEOUT)
    end

    it "matches nothing when the query cannot be embedded" do
      allow(Llm::WorkPackages::SemanticSearch).to receive(:query_vector).and_return(nil)

      expect(WorkPackage.where(instance.where)).to be_empty
    end

    context "with the exact search floor" do
      let(:floor) { "Queries::WorkPackages::Filter::SemanticSearchMixin::EXACT_SEARCH_CANDIDATE_FLOOR" }

      before do
        allow(WorkPackageEmbedding).to receive(sql_builder).and_call_original
        allow(WorkPackageEmbedding).to receive(:with_iterative_index_scan).and_call_original
      end

      it "searches exactly when there are few candidates" do
        expect(WorkPackage.where(instance.where)).to contain_exactly(close, semantic_only)

        expect(WorkPackageEmbedding).to have_received(sql_builder)
          .with(anything, hash_including(exact: true))
        expect(WorkPackageEmbedding).not_to have_received(:with_iterative_index_scan)
      end

      it "scans the HNSW index iteratively when there are many candidates" do
        stub_const(floor, 3)

        expect(WorkPackage.where(instance.where)).to contain_exactly(close, semantic_only)

        expect(WorkPackageEmbedding).to have_received(sql_builder)
          .with(anything, hash_including(exact: false))
        expect(WorkPackageEmbedding).to have_received(:with_iterative_index_scan)
      end

      it "searches exactly when the candidates are a small share of many embeddings" do
        stub_const(floor, 3)
        allow(WorkPackageEmbedding).to receive(:estimated_count).and_return(1_000_000)

        instance.where

        expect(WorkPackageEmbedding).not_to have_received(:with_iterative_index_scan)
      end
    end
  end

  describe "#semantic_distances" do
    before { login_as(create(:admin)) }

    it "maps the matches to their embedding distance, most similar first" do
      expect(instance.semantic_distances.keys).to eq([close.id, semantic_only.id])
      expect(instance.semantic_distances.values).to all(be_a(Numeric))
    end

    it "searches only once, so that annotating a page of work packages does not search again" do
      allow(WorkPackageEmbedding).to receive(sql_builder).and_call_original

      2.times { instance.semantic_distances }

      expect(WorkPackageEmbedding).to have_received(sql_builder).once
    end

    it "is empty when the query cannot be embedded" do
      allow(Llm::WorkPackages::SemanticSearch).to receive(:query_vector).and_return(nil)

      expect(instance.semantic_distances).to eq({})
    end
  end

  describe "when semantic search is unavailable" do
    before do
      allow(Llm::WorkPackages::SemanticSearch).to receive(:query_vector).and_call_original
    end

    context "with the feature flag off", with_flag: { semantic_search: false } do
      it "is not available, but stays valid and matches nothing when applied" do
        expect(instance).not_to be_available
        expect(instance).to be_valid
        expect(WorkPackage.where(instance.where)).to be_empty
      end
    end
  end

  describe "in a query" do
    let(:admin) { create(:admin) }
    let(:query) do
      build(:query, project: nil, user: admin).tap do |query|
        query.add_filter("semantic_typeahead", "**", ["login problems"])
        query.sort_criteria = [%w[semantic_similarity asc]]
      end
    end

    before do
      allow(Llm::WorkPackages::SemanticSearch).to receive(:available?).and_return(true)
      login_as(admin)
    end

    it "finds the semantic matches, most similar first" do
      expect(query.results.work_packages.to_a).to eq([close, semantic_only])
    end

    it "searches only once for the page and the total count of a request" do
      searches = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        searches << payload[:sql] if payload[:sql].include?("AS MATERIALIZED")
      end

      expect(query.results.work_packages.to_a).to eq([close, semantic_only])
      expect(query.results.work_packages.count(:id)).to eq(2)
      expect(searches.size).to eq(1)
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end

    it "fills the result limit with visible work packages before invisible, more similar ones" do
      stub_const("WorkPackageEmbedding::SEARCH_LIMIT", 1)

      query.user = create(:user, member_with_permissions: { semantic_only.project => %i[view_work_packages] })
      login_as(query.user)

      expect(query.results.work_packages).to contain_exactly(semantic_only)
    end

    it "only finds work packages visible to the user" do
      query.user = create(:user, member_with_permissions: { close.project => %i[view_work_packages] })
      login_as(query.user)

      expect(query.results.work_packages).to contain_exactly(close)
    end
  end
end
