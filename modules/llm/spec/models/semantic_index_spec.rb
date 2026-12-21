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

RSpec.describe SemanticIndex do
  include_context "with an embedding model offered"

  subject(:semantic_index) { build(:semantic_index) }

  it "starts out as not indexed" do
    expect(semantic_index.save).to be(true)
    expect(semantic_index.reload.status).to eq("not_indexed")
  end

  describe "#prefill_from_model" do
    subject(:semantic_index) { described_class.new(llm_model: first_model) }

    let(:first_model) do
      create(:llm_model, inference_provider: provider, admin_context_window: 8_192, embedding_vector_dimensions: 1024)
    end
    let(:second_model) do
      create(:llm_model, inference_provider: provider, admin_context_window: 32_768, embedding_vector_dimensions: 768)
    end

    it "fills blank values from the chosen model" do
      semantic_index.prefill_from_model(previous: nil)

      expect(semantic_index).to have_attributes(context_token_length: 8_192, embedding_vector_dimensions: 1024)
    end

    it "replaces what the previous model filled in" do
      semantic_index.prefill_from_model(previous: nil)
      semantic_index.llm_model = second_model

      semantic_index.prefill_from_model(previous: first_model)

      expect(semantic_index).to have_attributes(context_token_length: 32_768, embedding_vector_dimensions: 768)
    end

    it "keeps a value an administrator typed" do
      semantic_index.assign_attributes(llm_model: second_model, context_token_length: 4096,
                                       embedding_vector_dimensions: 512)

      semantic_index.prefill_from_model(previous: first_model)

      expect(semantic_index).to have_attributes(context_token_length: 4096, embedding_vector_dimensions: 512)
    end

    it "takes the model's own dimensions when it does not support custom dimensions" do
      create(:llm_capability_verdict, inference_provider: provider, model_id: second_model.external_id,
                                      capability: "custom_dimensions", state: "unsupported")
      semantic_index.assign_attributes(llm_model: second_model, embedding_vector_dimensions: 512)

      semantic_index.prefill_from_model(previous: first_model)

      expect(semantic_index).to have_attributes(embedding_vector_dimensions: 768, send_dimensions: false)
    end

    it "leaves a value empty when the chosen model does not know it" do
      semantic_index.prefill_from_model(previous: nil)
      semantic_index.llm_model = create(:llm_model, inference_provider: provider)

      semantic_index.prefill_from_model(previous: first_model)

      expect(semantic_index).to have_attributes(context_token_length: nil, embedding_vector_dimensions: nil)
    end

    context "with a model whose vectors are larger than can be stored" do
      let(:large_model) do
        create(:llm_model, inference_provider: provider, admin_context_window: 8_192).tap do |model|
          create(:llm_capability_verdict, inference_provider: provider, model_id: model.external_id,
                                          capability: "embeddings", state: "supported",
                                          detail: { "dimensions" => WorkPackageEmbedding::DIMENSIONS + 96 })
          create(:llm_capability_verdict, inference_provider: provider, model_id: model.external_id,
                                          capability: "custom_dimensions", state: "supported")
        end
      end

      it "caps the prefilled dimensions at the storable maximum when custom dimensions are supported" do
        semantic_index.llm_model = large_model

        semantic_index.prefill_from_model(previous: nil)

        expect(semantic_index).to have_attributes(embedding_vector_dimensions: WorkPackageEmbedding::DIMENSIONS,
                                                  send_dimensions: true)
      end

      it "keeps the model's own dimensions when custom dimensions are unsupported" do
        provider.capability_verdicts.find_by!(model_id: large_model.external_id, capability: "custom_dimensions")
                .update!(state: "unsupported")
        semantic_index.llm_model = large_model

        semantic_index.prefill_from_model(previous: nil)

        expect(semantic_index).to have_attributes(embedding_vector_dimensions: WorkPackageEmbedding::DIMENSIONS + 96,
                                                  send_dimensions: false)
      end

      it "replaces a capped value when another model is chosen" do
        semantic_index.llm_model = large_model
        semantic_index.prefill_from_model(previous: nil)
        semantic_index.llm_model = second_model

        semantic_index.prefill_from_model(previous: large_model)

        expect(semantic_index).to have_attributes(embedding_vector_dimensions: 768)
      end
    end
  end

  it "requires a title" do
    semantic_index.title = ""

    expect(semantic_index).not_to be_valid
    expect(semantic_index.errors.details[:title]).to include(error: :blank)
  end

  describe ".with_automatic_updates" do
    it "includes only the semantic indexes with automatic updates enabled" do
      enabled = create(:semantic_index)
      create(:semantic_index, automatic_updates: false)

      expect(described_class.with_automatic_updates).to contain_exactly(enabled)
    end
  end

  %i[embedding_vector_dimensions context_token_length batch_size].each do |attribute|
    it "requires a positive integer #{attribute}" do
      semantic_index.public_send(:"#{attribute}=", 0)

      expect(semantic_index).not_to be_valid
      expect(semantic_index.errors.details[attribute]).to include(a_hash_including(error: :greater_than))
    end
  end

  it "rejects embedding vector dimensions above the supported maximum" do
    semantic_index.embedding_vector_dimensions = WorkPackageEmbedding::DIMENSIONS + 1

    expect(semantic_index).not_to be_valid
    expect(semantic_index.errors.details[:embedding_vector_dimensions])
      .to include(a_hash_including(error: :less_than_or_equal_to, value: WorkPackageEmbedding::DIMENSIONS + 1))
  end

  describe "slots" do
    it "takes the lowest free slot" do
      first = create(:semantic_index)
      create(:semantic_index)
      first.destroy!

      expect(described_class.free_slot).to eq(1)
    end

    it "is limited to five" do
      create_list(:semantic_index, 5)

      expect(described_class).to be_limit_reached
      expect(semantic_index).not_to be_valid
      expect(semantic_index.errors.details[:base]).to include(error: :limit_reached, count: 5)
    end

    it "rejects a slot that is taken" do
      create(:semantic_index, slot: 2)
      semantic_index.slot = 2

      expect(semantic_index).not_to be_valid
      expect(semantic_index.errors.details[:slot]).to include(a_hash_including(error: :taken))
    end

    it "rejects a slot outside the range" do
      semantic_index.slot = 6

      expect(semantic_index).not_to be_valid
      expect(semantic_index.errors.details[:slot]).to include(a_hash_including(error: :inclusion))
    end
  end

  describe "#requested_dimensions" do
    it "is the index's dimensions while it sends them" do
      semantic_index = build(:semantic_index, embedding_vector_dimensions: 512, send_dimensions: true)

      expect(semantic_index.requested_dimensions).to eq(512)
    end

    it "is nil while it does not" do
      semantic_index = build(:semantic_index, embedding_vector_dimensions: 512, send_dimensions: false)

      expect(semantic_index.requested_dimensions).to be_nil
    end

    it "is nil for the model's own dimensions" do
      semantic_index = build(:semantic_index, embedding_vector_dimensions: 512, send_dimensions: true)
      semantic_index.llm_model.update!(embedding_vector_dimensions: 512)

      expect(semantic_index.requested_dimensions).to be_nil
    end

    it "does not follow a later change of the model's support" do
      semantic_index = create(:semantic_index, model_identifier: "bge-m3", embedding_vector_dimensions: 512)
      provider.capability_verdicts.find_by!(model_id: "bge-m3", capability: "custom_dimensions")
                .update!(state: "unsupported")

      expect(semantic_index.reload.requested_dimensions).to eq(512)
    end
  end

  it "rejects a batch size above the supported maximum" do
    semantic_index.batch_size = SemanticIndex::MAX_BATCH_SIZE + 1

    expect(semantic_index).not_to be_valid
    expect(semantic_index.errors.details[:batch_size])
      .to include(a_hash_including(error: :less_than_or_equal_to, value: SemanticIndex::MAX_BATCH_SIZE + 1))
  end

  describe "#status" do
    it "is derived from the claimed batch, the embeddings and the error message" do
      expect(create(:semantic_index).status).to eq("not_indexed")
      expect(create(:semantic_index, :ready).status).to eq("ready")
      expect(create(:semantic_index, :indexing).status).to eq("indexing")
      expect(create(:semantic_index, :indexing, :ready).status).to eq("indexing")
      expect(create(:semantic_index, error_message: "Some Error").status).to eq("failed")
    end

    it "stays ready with an error message while the index is searchable" do
      expect(create(:semantic_index, :ready, error_message: "Some Error").status).to eq("ready")
    end

    it "is no longer indexing once the claimed batch finished" do
      semantic_index = create(:semantic_index, :ready, :indexing)
      GoodJob::Job.where(batch_id: semantic_index.indexing_batch_id).update_all(finished_at: Time.current)

      expect(semantic_index.status).to eq("ready")
    end
  end

  describe "#searchable?" do
    it "is true once a work package is embedded, also while re-indexing" do
      expect(create(:semantic_index, :ready)).to be_searchable
      expect(create(:semantic_index, :ready, :indexing)).to be_searchable
    end

    it "is false without embedded work packages" do
      expect(create(:semantic_index)).not_to be_searchable
      expect(create(:semantic_index, :indexing)).not_to be_searchable
    end

    it "is false when no work package could be embedded" do
      semantic_index = create(:semantic_index)
      create(:work_package_embedding, semantic_index:, embedding: nil, failed_at: Time.current)

      expect(semantic_index).not_to be_searchable
    end
  end

  describe "#active?" do
    let(:semantic_index) { create(:semantic_index, :ready) }

    it "is active once the semantic search binding references it" do
      expect { connection.feature_bindings.create!(feature_key: "semantic_search", semantic_index:) }
        .to change(semantic_index, :active?).from(false).to(true)
    end
  end
end
