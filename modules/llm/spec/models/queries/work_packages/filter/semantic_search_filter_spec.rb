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

RSpec.describe Queries::WorkPackages::Filter::SemanticSearchFilter do
  let(:instance) { described_class.create!(name: :semantic_search, operator: "**", values: ["login problems"]) }

  shared_let(:open_status) { create(:status) }
  shared_let(:closed_status) { create(:closed_status) }
  shared_let(:similar_open) { create(:work_package, status: open_status) }
  shared_let(:similar_closed) { create(:work_package, status: closed_status) }
  shared_let(:unrelated) { create(:work_package, status: open_status) }

  shared_let(:semantic_index) { create(:semantic_index) }

  shared_let(:active_semantic_index) do
    create(:llm_feature_binding, llm_connection: create(:llm_connection), feature_key: "semantic_search",
                                 semantic_index:)
  end

  shared_let(:embeddings) do
    active_semantic_index
    create(:work_package_embedding, work_package: similar_open, semantic_index:, embedding: [0.1, 0.2, 0.3])
    create(:work_package_embedding, work_package: similar_closed, semantic_index:, embedding: [0.2, 0.2, 0.2])
    create(:work_package_embedding, work_package: unrelated, semantic_index:, embedding: [-0.1, -0.2, -0.3])
    # A similar embedding from another index must neither match nor leak in.
    create(:work_package_embedding, work_package: similar_open, embedding: [0.1, 0.2, 0.3])
  end

  before do
    allow(Llm::WorkPackages::SemanticSearch).to receive(:query_vector)
      .with("login problems")
      .and_return(WorkPackageEmbedding.vector_literal([0.1, 0.2, 0.3]))
  end

  describe "#available?" do
    it "follows the availability of semantic search" do
      allow(Llm::WorkPackages::SemanticSearch).to receive(:available?).and_return(false)
      expect(instance).not_to be_available

      allow(Llm::WorkPackages::SemanticSearch).to receive(:available?).and_return(true)
      expect(instance).to be_available
    end
  end

  describe "#where" do
    before { login_as(create(:admin)) }

    it "restricts to the work packages within the semantic distance" do
      expect(WorkPackage.where(instance.where)).to contain_exactly(similar_open, similar_closed)
    end

    it "searches the nearest neighbors in the active semantic index up to the search limit" do
      allow(WorkPackageEmbedding).to receive(:work_package_ids_within_search_distance_sql).and_call_original

      instance.where

      expect(WorkPackageEmbedding).to have_received(:work_package_ids_within_search_distance_sql)
        .with(anything, hash_including(limit: WorkPackageEmbedding::SEARCH_LIMIT, slot: semantic_index.slot))
    end

    it "searches exactly when there are few candidates" do
      allow(WorkPackageEmbedding).to receive(:work_package_ids_within_search_distance_sql).and_call_original
      allow(WorkPackageEmbedding).to receive(:with_iterative_index_scan).and_call_original

      expect(WorkPackage.where(instance.where)).to contain_exactly(similar_open, similar_closed)

      expect(WorkPackageEmbedding).to have_received(:work_package_ids_within_search_distance_sql)
        .with(anything, hash_including(exact: true))
      expect(WorkPackageEmbedding).not_to have_received(:with_iterative_index_scan)
    end

    it "scans the HNSW index iteratively when there are many candidates" do
      stub_const("Queries::WorkPackages::Filter::SemanticSearchMixin::EXACT_SEARCH_CANDIDATE_FLOOR", 3)
      allow(WorkPackageEmbedding).to receive(:work_package_ids_within_search_distance_sql).and_call_original
      allow(WorkPackageEmbedding).to receive(:with_iterative_index_scan).and_call_original

      expect(WorkPackage.where(instance.where)).to contain_exactly(similar_open, similar_closed)

      expect(WorkPackageEmbedding).to have_received(:work_package_ids_within_search_distance_sql)
        .with(anything, hash_including(exact: false))
      expect(WorkPackageEmbedding).to have_received(:with_iterative_index_scan)
    end

    it "searches exactly when the candidates are a small share of many embeddings" do
      stub_const("Queries::WorkPackages::Filter::SemanticSearchMixin::EXACT_SEARCH_CANDIDATE_FLOOR", 3)
      allow(WorkPackageEmbedding).to receive(:estimated_count).and_return(1_000_000)
      allow(WorkPackageEmbedding).to receive(:with_iterative_index_scan).and_call_original

      instance.where

      expect(WorkPackageEmbedding).not_to have_received(:with_iterative_index_scan)
    end

    it "matches nothing when the query cannot be embedded" do
      allow(Llm::WorkPackages::SemanticSearch).to receive(:query_vector).and_return(nil)

      expect(WorkPackage.where(instance.where)).to be_empty
    end
  end

  describe "when semantic search is unavailable" do
    before do
      allow(Llm::WorkPackages::SemanticSearch).to receive(:query_vector).and_call_original
    end

    context "with the feature flag off", with_flag: { semantic_search: false } do
      it "is unavailable and matches nothing" do
        expect(instance).not_to be_available
        expect(WorkPackage.where(instance.where)).to be_empty
      end
    end

    context "when pgvector is unavailable", with_flag: { semantic_search: true } do
      before do
        allow(OpenProject::Llm::Pgvector).to receive(:available?).and_return(false)
      end

      it "is unavailable and matches nothing" do
        expect(instance).not_to be_available
        expect(WorkPackage.where(instance.where)).to be_empty
      end
    end
  end

  describe "#valid?" do
    before do
      allow(Llm::WorkPackages::SemanticSearch).to receive(:available?).and_return(true)
    end

    it "is valid when the query embeds" do
      expect(instance).to be_valid
    end

    it "is invalid when the query cannot be embedded" do
      allow(Llm::WorkPackages::SemanticSearch).to receive(:query_vector).and_return(nil)

      expect(instance).not_to be_valid
      expect(instance.errors[:values]).to include(I18n.t("activerecord.errors.messages.semantic_search_unavailable"))
    end
  end

  describe "in a query" do
    let(:admin) { create(:admin) }
    let(:query) do
      build(:query, project: nil, user: admin).tap do |query|
        query.add_filter("semantic_search", "**", ["login problems"])
        query.add_filter("status_id", "o", [])
        query.sort_criteria = [%w[semantic_similarity asc]]
      end
    end

    before do
      allow(Llm::WorkPackages::SemanticSearch).to receive(:available?).and_return(true)
      login_as(admin)
    end

    it "combines with other filters" do
      expect(query.results.work_packages).to contain_exactly(similar_open)
    end

    it "searches only once for the page and the total count of a request" do
      searches = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        searches << payload[:sql] if payload[:sql].include?("AS MATERIALIZED")
      end

      expect(query.results.work_packages.to_a).to contain_exactly(similar_open)
      expect(query.results.work_packages.count(:id)).to eq(1)
      expect(searches.size).to eq(1)
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end

    it "only finds work packages visible to the user" do
      invisible_similar = create(:work_package, status: open_status)
      create(:work_package_embedding, work_package: invisible_similar, semantic_index:, embedding: [0.1, 0.2, 0.3])

      query.user = create(:user, member_with_permissions: { similar_open.project => %i[view_work_packages] })
      login_as(query.user)

      expect(query.results.work_packages).to contain_exactly(similar_open)
    end

    it "fills the result limit with visible work packages before invisible, more similar ones" do
      invisible_closest = create(:work_package, status: open_status)
      create(:work_package_embedding, work_package: invisible_closest, semantic_index:, embedding: [0.1, 0.2, 0.3])
      stub_const("WorkPackageEmbedding::SEARCH_LIMIT", 1)

      query.user = create(:user, member_with_permissions: { similar_closed.project => %i[view_work_packages] })
      query.filters.reject! { it.name == :status_id }
      login_as(query.user)

      expect(query.results.work_packages).to contain_exactly(similar_closed)
    end

    context "with a result limit of 1" do
      before { stub_const("WorkPackageEmbedding::SEARCH_LIMIT", 1) }

      it "fills the limit with work packages matching the other filters before more similar ones" do
        query.filters.reject! { it.name == :status_id }
        query.add_filter("status_id", "c", [])

        expect(query.results.work_packages).to contain_exactly(similar_closed)
      end

      it "fills the limit with work packages of the query's project before more similar ones" do
        query.filters.reject! { it.name == :status_id }
        query.project = similar_closed.project

        expect(query.results.work_packages).to contain_exactly(similar_closed)
      end
    end
  end
end
