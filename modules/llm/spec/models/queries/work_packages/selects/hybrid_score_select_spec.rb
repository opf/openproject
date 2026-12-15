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

RSpec.describe Queries::WorkPackages::Selects::HybridScoreSelect do
  shared_let(:admin) { create(:admin) }
  # Text match (most recent), no semantic match: text rank 1, RRF 1/61.
  shared_let(:text_recent) do
    create(:work_package, subject: "Login problems guide", updated_at: 1.day.ago)
  end
  # Text match (older) and semantic match (closest): text rank 2 + semantic rank 1,
  # RRF 1/62 + 1/61 — the highest score.
  shared_let(:both) do
    create(:work_package, subject: "Login problems handbook", updated_at: 3.days.ago)
  end
  # Semantic match only: semantic rank 2, RRF 1/62.
  shared_let(:semantic_only) { create(:work_package, subject: "Users cannot sign in") }
  shared_let(:unrelated) { create(:work_package, subject: "Quarterly roadmap planning") }

  shared_let(:semantic_index) { create(:semantic_index) }

  shared_let(:active_semantic_index) do
    create(:llm_feature_binding, llm_connection: create(:llm_connection), feature_key: "semantic_search",
                                 semantic_index:)
  end

  shared_let(:embeddings) do
    active_semantic_index
    create(:work_package_embedding, work_package: both, semantic_index:, embedding: [0.1, 0.2, 0.3])
    create(:work_package_embedding, work_package: semantic_only, semantic_index:, embedding: [0.2, 0.2, 0.2])
    create(:work_package_embedding, work_package: text_recent, semantic_index:, embedding: [-0.1, -0.2, -0.3])
  end

  let(:query) do
    build(:query, project: nil, user: admin).tap do |query|
      query.sort_criteria = [%w[hybrid_score desc]]
    end
  end

  before do
    allow(Llm::WorkPackages::SemanticSearch).to receive_messages(
      available?: true,
      query_vector: WorkPackageEmbedding.vector_literal([0.1, 0.2, 0.3])
    )
    login_as(admin)
  end

  it "orders the union of text and semantic results by RRF score" do
    query.add_filter("hybrid_search", "**", ["login problems"])

    expect(query.results.work_packages.to_a).to eq([both, text_recent, semantic_only])
  end

  context "with a lower ranked text match" do
    # Text match (oldest), no semantic match: text rank 3, RRF 1/63.
    let!(:text_old) do
      create(:work_package, subject: "Login problems archive", updated_at: 5.days.ago)
    end

    it "weights text and semantic ranks equally" do
      query.add_filter("hybrid_search", "**", ["login problems"])

      expect(query.results.work_packages.to_a).to eq([both, text_recent, semantic_only, text_old])
    end

    it "boosts semantic matches by their rank among all text matches" do
      stub_const("WorkPackageEmbedding::SEARCH_LIMIT", 1)
      query.add_filter("hybrid_search", "**", ["login problems"])

      expect(query.results.work_packages.to_a).to eq([both, text_recent, text_old])
    end

    it "orders text matches beyond the ranked ones by recency" do
      stub_const("Queries::WorkPackages::Filter::HybridSearchFilter::TEXT_RANKING_LIMIT", 1)
      query.add_filter("hybrid_search", "**", ["login problems"])

      expect(query.results.work_packages.to_a).to eq([text_recent, both, semantic_only, text_old])
    end
  end

  it "keeps the order consistent across pages" do
    query.add_filter("hybrid_search", "**", ["login problems"])
    work_packages = query.results.work_packages

    pages = Array.new(3) { |page| work_packages.limit(1).offset(page).to_a }

    expect(pages.flatten).to eq([both, text_recent, semantic_only])
  end

  it "orders by RRF score within groups" do
    query.add_filter("hybrid_search", "**", ["login problems"])
    query.group_by = "project"

    expect(query.results.work_packages.to_a).to contain_exactly(both, text_recent, semantic_only)
  end

  context "with many more recent text matches the user cannot see" do
    # With RRF_K = 1, among the visible work packages: the text match scores 1/2
    # (text rank 1), the semantic match 1/3 (semantic rank 2). Ranks counted across
    # all work packages would put the text match behind the invisible ones (text
    # rank 4: 1/5), below the semantic match.
    let(:project) { create(:project) }
    let(:user) { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }
    let!(:visible_text_match) do
      create(:work_package, project:, subject: "Login problems on mobile", updated_at: 10.days.ago)
    end
    let!(:visible_both) do
      create(:work_package, project:, subject: "Login problems, cannot sign in", updated_at: 20.days.ago).tap do |work_package|
        create(:work_package_embedding, work_package:, semantic_index:, embedding: [0.1, 0.2, 0.3])
      end
    end
    let!(:visible_semantic_match) do
      create(:work_package, project:, subject: "Cannot sign in on mobile").tap do |work_package|
        create(:work_package_embedding, work_package:, semantic_index:, embedding: [0.2, 0.2, 0.2])
      end
    end

    before do
      stub_const("Queries::WorkPackages::Filter::HybridSearchFilter::RRF_K", 1)
      create_list(:work_package, 3, subject: "Login problems elsewhere", updated_at: 1.hour.ago)
      query.user = user
      login_as(user)
    end

    it "ranks among the visible work packages only" do
      query.add_filter("hybrid_search", "**", ["login problems"])

      expect(query.results.work_packages.to_a).to eq([visible_both, visible_text_match, visible_semantic_match])
    end
  end

  it "uses a constant order when no hybrid search filter is present" do
    expect(described_class.rrf_order_sql(query)).to eq described_class::NO_SCORE_SQL
  end

  context "when semantic search is unavailable" do
    before do
      allow(Llm::WorkPackages::SemanticSearch).to receive(:available?).and_call_original
      allow(Llm::WorkPackages::SemanticSearch).to receive(:query_vector).and_call_original
    end

    context "with the feature flag off", with_flag: { semantic_search: false } do
      it "degrades to the text-based results ordered by recency" do
        query.add_filter("hybrid_search", "**", ["login problems"])

        expect(query.results.work_packages.to_a).to eq([text_recent, both])
      end
    end

    context "when the query cannot be embedded" do
      before do
        allow(Llm::WorkPackages::SemanticSearch).to receive(:query_vector).and_return(nil)
      end

      it "degrades to the text-based results ordered by recency" do
        query.add_filter("hybrid_search", "**", ["login problems"])

        expect(query.results.work_packages.to_a).to eq([text_recent, both])
      end
    end
  end
end
