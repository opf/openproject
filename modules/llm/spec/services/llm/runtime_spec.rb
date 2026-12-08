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

RSpec.describe Llm::Runtime, with_flag: { llm_connection: true, semantic_search: true },
                             with_settings: { llm_features_enabled: true } do
  subject(:resolution) { described_class.for(feature_key, override:) }

  let(:feature_key) { :description_assistant }
  let(:override) { nil }

  context "with a feature whose own toggle is off" do
    let(:feature_key) { :spec_only_unavailable_feature }

    before do
      OpenProject::Llm::Features.register(feature_key, kind: :chat, enabled: -> { false })
      create(:inference_provider, :with_models, default_chat_model_identifier: "qwen3.6-27b")
    end

    after { OpenProject::Llm::Features.all.delete(feature_key) }

    it "fails closed although a model would resolve" do
      expect(resolution.status).to eq(:feature_disabled)
      expect(resolution.model_id).to be_nil
    end
  end

  context "without a connection" do
    it { expect(resolution.status).to eq(:no_connection) }
  end

  context "with the AI features switched off", with_settings: { llm_features_enabled: false } do
    before { create(:inference_provider, :with_models) }

    it { expect(resolution.status).to eq(:no_connection) }
  end

  context "with the AI features switched on" do
    let!(:provider) { create(:inference_provider, :with_models) }
    let(:connection) { LlmConnection.current }

    it "is unbound until a model is chosen" do
      expect(resolution.status).to eq(:unbound)
      expect(resolution.model_id).to be_nil
    end

    it "falls back to the connection default" do
      connection.update!(default_chat_model: provider.models.find_by(external_id: "qwen3.6-27b"))

      expect(resolution).to be_ready
      expect(resolution.model_id).to eq("qwen3.6-27b")
    end

    it "prefers the feature binding over the connection default" do
      connection.update!(default_chat_model: provider.models.find_by(external_id: "qwen3.6-27b"))
      create(:llm_feature_binding, llm_connection: connection, feature_key: "description_assistant", model_identifier: "bge-m3")

      expect(resolution.model_id).to eq("bge-m3")
    end

    context "with a per-item override" do
      let(:override) { provider.models.find_by!(external_id: "qwen3.6-27b").id }

      it "wins over the binding" do
        create(:llm_feature_binding, llm_connection: connection, feature_key: "description_assistant", model_identifier: "bge-m3")

        expect(resolution.model_id).to eq("qwen3.6-27b")
      end

      # semantic_search's vectors were written with the index's model; a different
      # one at query time is silently wrong answers, not a preference.
      it "is ignored by a feature that is not overridable" do
        semantic_index = create(:semantic_index, state: "ready", model_identifier: "bge-m3", embedding_vector_dimensions: 3)
        create(:llm_feature_binding, llm_connection: connection, feature_key: "semantic_search",
                                     semantic_index:)
        create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings",
                                        state: "supported", source: "admin")

        resolution = described_class.for(:semantic_search, override:)

        expect(resolution.model_id).to eq("bge-m3")
      end
    end

    it "takes the model of the active semantic index" do
      create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings",
                                      state: "supported", source: "admin")
      create(:llm_feature_binding, llm_connection: connection, feature_key: "semantic_search",
                                   model_identifier: "qwen3.6-27b",
                                   semantic_index: create(:semantic_index, model_identifier: "bge-m3"))

      expect(described_class.for(:semantic_search).model_id).to eq("bge-m3")
    end

    # Substituting the default here would silently change the output of a
    # transform an administrator configured deliberately.
    context "when the chosen model is gone from the catalogue" do
      let(:override) { LlmModel.maximum(:id).to_i + 1 }

      before { connection.update!(default_chat_model: provider.models.find_by(external_id: "qwen3.6-27b")) }

      it "fails closed rather than falling back" do
        expect(resolution.status).to eq(:model_missing)
        expect(resolution.model_id).to be_nil
      end
    end

    context "when the chosen model has been withdrawn" do
      let(:override) { create(:llm_model, :withdrawn, inference_provider: provider, external_id: "vanished-model").id }

      it "fails closed and names it" do
        expect(resolution.status).to eq(:model_missing)
        expect(resolution.model_id).to eq("vanished-model")
      end
    end
  end

  describe "capability gating" do
    let(:feature_key) { :semantic_search }
    let!(:provider) { create(:inference_provider, :with_models) }
    let(:connection) { LlmConnection.current }

    before do
      semantic_index = create(:semantic_index, state: "ready", model_identifier: "qwen3.6-27b",
                                               embedding_vector_dimensions: 3)
      create(:llm_feature_binding, llm_connection: connection, feature_key: "semantic_search", semantic_index:)
    end

    it "blocks on a definite unsupported verdict" do
      create(:llm_capability_verdict, inference_provider: provider, model_id: "qwen3.6-27b", capability: "embeddings",
                                      state: "unsupported", source: "probe")

      expect(resolution.status).to eq(:incapable)
      expect(resolution.missing_capabilities).to eq([:embeddings])
    end

    # Refusing on "we could not tell" would make most self-hosted servers
    # unusable, since the model list carries no capability information at all.
    it "does not block when the verdict is unknown" do
      create(:llm_capability_verdict, inference_provider: provider, model_id: "qwen3.6-27b", capability: "embeddings",
                                      state: "unknown", source: "probe")

      expect(resolution).to be_ready
    end

    it "does not block when there is no verdict at all" do
      expect(resolution).to be_ready
    end
  end

  describe "running a request", :llm_server_helpers, :webmock do
    let!(:provider) { create(:inference_provider, :with_models, default_chat_model_identifier: "qwen3.6-27b") }
    let(:connection) { LlmConnection.current }

    it "sends a completion for the resolved model" do
      mock_llm_chat_response("https://example.com/v1", content: "pong")

      expect(resolution.chat(max_retries: 0).ask("ping").content).to eq("pong")
      expect(WebMock).to have_requested(:post, "https://example.com/v1/chat/completions")
        .with(body: hash_including("model" => "qwen3.6-27b"))
    end

    it "refuses when the feature is not ready" do
      allow(Setting).to receive(:llm_features_enabled?).and_return(false)

      expect { resolution.chat }.to raise_error(Llm::Errors::NotReady) { |e| expect(e.status).to eq(:no_connection) }
    end

    # Features are resolved by kind, so asking a chat feature to embed means a
    # caller has confused two features.
    it "refuses to embed through a chat feature" do
      expect { resolution.embed("hello") }
        .to raise_error(Llm::Errors::NotReady) { |e| expect(e.status).to eq(:wrong_kind) }
    end

    context "with an embedding feature" do
      let(:feature_key) { :semantic_search }

      before { connection.update!(default_embedding_model: provider.models.find_by(external_id: "bge-m3")) }

      it "requests a vector for the resolved model" do
        mock_llm_embeddings_response("https://example.com/v1", dimensions: 8)

        expect(resolution.embed("hello", max_retries: 0).vectors.length).to eq(8)
      end

      it "refuses to chat through an embedding feature" do
        expect { resolution.chat }
          .to raise_error(Llm::Errors::NotReady) { |e| expect(e.status).to eq(:wrong_kind) }
      end
    end
  end
end
