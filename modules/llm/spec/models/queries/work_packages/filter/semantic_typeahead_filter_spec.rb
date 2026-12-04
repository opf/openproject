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

  shared_let(:close) { create(:work_package, subject: "Login problems handbook") }
  # No textual overlap with the query: only its embedding can match.
  shared_let(:semantic_only) { create(:work_package, subject: "Users cannot sign in") }
  shared_let(:far) { create(:work_package, subject: "Login problems guide") }
  shared_let(:unrelated) { create(:work_package, subject: "Quarterly roadmap planning") }

  shared_let(:semantic_index) { create(:semantic_index, state: "ready") }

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
      .with("login problems")
      .and_return(WorkPackageEmbedding.vector_literal([0.1, 0.2, 0.3]))
  end

  describe "#where" do
    before { login_as(create(:admin)) }

    it "matches only the work packages within search distance, regardless of text" do
      expect(WorkPackage.where(instance.where)).to contain_exactly(close, semantic_only)
    end

    context "with a term the typeahead resolves by keyword" do
      let(:instance) do
        described_class.create!(name: :semantic_typeahead, operator: "**", values: ["closed #{close.type.name}"])
      end

      it "matches nothing without embedding the term" do
        expect(WorkPackage.where(instance.where)).to be_empty
        expect(Llm::WorkPackages::SemanticSearch).not_to have_received(:query_vector)
      end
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
      it "stays valid and matches nothing" do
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
