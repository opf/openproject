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

RSpec.describe SemanticIndexes::CreateService do
  include_context "with an embedding model offered"

  let(:user) { build_stubbed(:admin) }
  let(:embedding_model) { provider.models.find_by!(external_id: "bge-m3") }
  let(:params) do
    { title: "Nomic small", description: "Trial", llm_model_id: embedding_model.id,
      embedding_vector_dimensions: 768, context_token_length: 2048 }
  end

  subject(:result) { described_class.new(user:).call(params) }

  def active_semantic_index = SemanticIndex.semantic_search_binding.semantic_index

  it "creates the semantic index" do
    expect(result).to be_success
    expect(result.result).to have_attributes(title: "Nomic small", status: "not_indexed")
  end

  it "activates the first created semantic index" do
    expect(result).to be_success
    expect(active_semantic_index).to eq(result.result)
    expect(result.result).to be_active
  end

  context "when another semantic index is already active" do
    let!(:active) { create(:semantic_index, :ready) }

    before { connection.feature_bindings.create!(feature_key: "semantic_search", semantic_index: active) }

    it "keeps the active semantic index" do
      expect(result).to be_success
      expect(active_semantic_index).to eq(active)
      expect(result.result).not_to be_active
    end
  end

  context "when a semantic index exists but none is active" do
    let!(:existing) { create(:semantic_index) }

    it "does not activate the new semantic index either" do
      expect(result).to be_success
      expect(active_semantic_index).to be_nil
      expect(result.result).not_to be_active
    end
  end

  context "as a regular user" do
    let(:user) { build_stubbed(:user) }

    it "fails without activating anything" do
      expect(result).to be_failure
      expect(active_semantic_index).to be_nil
    end
  end

  it "assigns the lowest free slot" do
    create(:semantic_index, slot: 1)
    create(:semantic_index, slot: 3)

    expect(result).to be_success
    expect(result.result.slot).to eq(2)
  end

  it "ignores a requested slot" do
    result = described_class.new(user:).call(params.merge(slot: 4))

    expect(result.result.slot).to eq(1)
  end

  context "when all slots are taken" do
    before { create_list(:semantic_index, SemanticIndex::SLOTS.size) }

    it "fails" do
      expect(result).to be_failure
      expect(result.errors.details[:base]).to include(error: :limit_reached, count: 5)
    end
  end
end
