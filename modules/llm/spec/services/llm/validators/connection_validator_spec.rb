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

RSpec.describe Llm::Validators::ConnectionValidator, :llm_server_helpers, :webmock,
               with_flag: { llm_connection: true }, with_settings: { llm_features_enabled: true } do
  subject(:report) { described_class.new(connection).call }

  let(:base_url) { "https://example.com/v1" }
  let(:connection) { create(:llm_connection, :with_models, base_url:) }

  def result_for(group, key)
    report.group(group)&.result_for(key)
  end

  # A binding can only be saved to a model the server offers; it dangles once
  # a later refresh withdraws that model.
  def bind_to_withdrawn_model(feature_key, model_id, **)
    llm_model = create(:llm_model, llm_connection: connection, external_id: model_id)
    create(:llm_feature_binding, llm_connection: connection, feature_key:, model_id:, **)
    llm_model.update!(active: false)
  end

  context "with a healthy connection" do
    before do
      mock_llm_models_response(base_url)
      connection.update!(default_chat_model: connection.models.find_by(external_id: "qwen3.6-27b"))
    end

    it "passes the configuration and server groups" do
      expect(result_for(:configuration, :base_url_present).state).to eq(:success)
      expect(result_for(:server, :reachable).state).to eq(:success)
      expect(result_for(:server, :credentials_accepted).state).to eq(:success)
    end

    # The billed request only runs when an administrator asks for it.
    it "skips inference unless a deep check was asked for" do
      expect(report.group(:inference)).to be_nil
      expect(WebMock).not_to have_requested(:post, "#{base_url}/chat/completions")
    end

    context "when a deep check is asked for" do
      before do
        connection.deep_health_check = true
        mock_llm_chat_response(base_url, content: "pong")
      end

      it "sends a completion and reports the round trip" do
        expect(result_for(:inference, :chat_round_trip).state).to eq(:success)
        expect(WebMock).to have_requested(:post, "#{base_url}/chat/completions").once
      end
    end
  end

  describe "the inference group" do
    before do
      mock_llm_models_response(base_url)
      connection.deep_health_check = true
    end

    it "names a model the server has no route for" do
      connection.update!(default_chat_model: connection.models.find_by(external_id: "qwen3.6-27b"))
      mock_llm_chat_response(base_url, response_code: 404)

      result = result_for(:inference, :chat_round_trip)

      expect(result.state).to eq(:failure)
      expect(result.code).to eq(:model_not_served)
      expect(result.context[:model]).to eq("qwen3.6-27b")
    end

    it "tests a model that can chat when no default is chosen" do
      create(:llm_model, :withdrawn, llm_connection: connection, external_id: "abandoned-7b")
      create(:llm_capability_verdict, llm_connection: connection, model_id: "bge-m3", capability: "embeddings",
                                      state: "supported", source: "probe")
      mock_llm_chat_response(base_url)

      expect(result_for(:inference, :chat_round_trip).state).to eq(:success)
      expect(WebMock).to have_requested(:post, "#{base_url}/chat/completions")
        .with(body: hash_including("model" => "qwen3.6-27b"))
    end
  end

  context "when the server publishes no model list" do
    before { mock_llm_models_response(base_url, response_code: 405) }

    # The case that motivated manual model entry: a gateway exposing only chat.
    it "is still reachable, and says the key could not be verified" do
      expect(result_for(:server, :reachable).state).to eq(:success)
      expect(result_for(:server, :credentials_accepted).state).to eq(:warning)
      expect(result_for(:server, :credentials_accepted).code).to eq(:no_models_endpoint)
    end

    it "can still prove the connection works through inference" do
      connection.deep_health_check = true
      connection.update!(default_chat_model: connection.models.find_by(external_id: "qwen3.6-27b"))
      mock_llm_chat_response(base_url)

      expect(result_for(:inference, :chat_round_trip).state).to eq(:success)
    end
  end

  # A stored connection can reach this with a URL the contract would refuse,
  # because provisioning from the environment does not run the contract.
  context "when the model list answers 404" do
    before { mock_llm_models_response(base_url, response_code: 404) }

    it "says the model list is missing at this address, as saving the connection does" do
      expect(result_for(:server, :reachable).state).to eq(:success)
      expect(result_for(:server, :credentials_accepted).state).to eq(:failure)
      expect(result_for(:server, :credentials_accepted).code).to eq(:models_endpoint_missing)
    end
  end

  context "when the key is rejected" do
    before { mock_llm_models_response(base_url, response_code: 401) }

    it "separates reachability from authentication" do
      expect(result_for(:server, :reachable).state).to eq(:success)
      expect(result_for(:server, :credentials_accepted).state).to eq(:failure)
      expect(report).to be_unhealthy
    end
  end

  context "when the server cannot be reached" do
    before { mock_llm_models_response(base_url, timeout: true) }

    it "fails reachability and skips the credential check" do
      expect(result_for(:server, :reachable).state).to eq(:failure)
      expect(result_for(:server, :credentials_accepted).state).to eq(:skipped)
    end
  end

  context "without a base URL" do
    let(:connection) { create(:llm_connection).tap { |c| c.update_column(:base_url, "") } }

    it "fails and does not ask the server anything" do
      expect(result_for(:configuration, :base_url_present).state).to eq(:failure)
      expect(report.group(:server)).to be_nil
      expect(WebMock).not_to have_requested(:get, "#{base_url}/models")
    end
  end

  describe "the server group" do
    context "with a format whose catalogue comes from the registry" do
      let(:connection) { create(:llm_connection, :with_models, base_url:, api_format: "anthropic") }

      it "omits the group instead of rendering it empty" do
        expect(report.group(:server)).to be_nil
        expect(WebMock).not_to have_requested(:get, "#{base_url}/models")
      end
    end

    context "with a gateway that serves the model list in OpenAI shape" do
      let(:base_url) { "https://openrouter.ai/api/v1" }
      let(:connection) { create(:llm_connection, :with_models, base_url:, api_format: "openrouter") }

      before { mock_llm_models_response(base_url) }

      it "probes it like an OpenAI endpoint" do
        expect(result_for(:server, :reachable).state).to eq(:success)
        expect(result_for(:server, :credentials_accepted).state).to eq(:success)
      end
    end
  end

  describe "the models group" do
    before { mock_llm_models_response(base_url) }

    it "asks for a refresh when the settings changed after the last one" do
      connection.update!(connection_fingerprint: "a-different-deployment")

      result = result_for(:models, :catalogue_fresh)

      expect(result.state).to eq(:warning)
      expect(result.code).to eq(:catalogue_stale_settings)
    end

    it "warns when the model list was never retrieved" do
      connection.update_column(:last_synced_at, nil)

      result = result_for(:models, :catalogue_fresh)

      expect(result.state).to eq(:warning)
      expect(result.code).to eq(:catalogue_never_fetched)
    end

    it "names the date of a model list retrieved too long ago" do
      synced_at = (Llm::Validators::ModelValidator::STALE_AFTER + 1.day).ago
      connection.update_column(:last_synced_at, synced_at)

      result = result_for(:models, :catalogue_fresh)

      expect(result.state).to eq(:warning)
      expect(result.code).to eq(:catalogue_stale)
      expect(result.context[:fetched_at]).to eq(I18n.l(synced_at.to_date))
    end

    it "passes a default chat model the server offers" do
      connection.update!(default_chat_model: connection.models.find_by!(external_id: "qwen3.6-27b"))

      expect(result_for(:models, :default_chat_model).state).to eq(:success)
    end

    it "names a default chat model the server no longer offers" do
      default = connection.models.find_by!(external_id: "qwen3.6-27b")
      connection.update!(default_chat_model: default)
      default.update!(active: false)

      result = result_for(:models, :default_chat_model)

      expect(result.state).to eq(:warning)
      expect(result.code).to eq(:default_model_missing)
      expect(result.context[:model]).to eq("qwen3.6-27b")
    end

    context "with an embedding feature available", with_flag: { llm_connection: true, semantic_search: true } do
      it "leaves it to the active Semantic Index instead of asking for a model" do
        result = result_for(:features, :bindings_resolvable)

        expect(result.context[:features]).to eq("Text assistant")
      end
    end

    describe "the active Semantic Index" do
      let(:semantic_index) { create(:semantic_index, state: "ready") }

      before do
        connection.capability_verdicts.create!(model_id: "bge-m3", capability: "embeddings",
                                               state: "supported", source: "probe", checked_at: Time.current)
        connection.feature_bindings.create!(feature_key: "semantic_search", semantic_index:)
      end

      it "passes while its model is still offered" do
        expect(result_for(:features, :active_semantic_index_intact).state).to eq(:success)
      end

      it "fails once its model has left the catalogue" do
        connection.models.find_by!(external_id: "bge-m3").update!(active: false)

        result = result_for(:features, :active_semantic_index_intact)

        expect(result.state).to eq(:failure)
        expect(result.code).to eq(:semantic_index_model_missing)
        expect(result.context).to include(title: semantic_index.title, model: "bge-m3")
      end
    end
  end

  # HealthReports::ResultComponent resolves a check's label from its key and its
  # explanation from its code, so a key with no translation renders as
  # "translation missing" rather than failing anywhere a spec would notice.
  describe "translations" do
    let(:scenarios) do
      [
        -> { mock_llm_models_response(base_url) },
        -> { mock_llm_models_response(base_url, response_code: 401) },
        -> { mock_llm_models_response(base_url, response_code: 404) },
        -> { mock_llm_models_response(base_url, timeout: true) },
        -> { deep_check { mock_llm_chat_response(base_url) } },
        -> { deep_check { mock_llm_chat_response(base_url, response_code: 401) } },
        -> { deep_check { mock_llm_chat_response(base_url, response_code: 404) } },
        -> { deep_check { mock_llm_chat_response(base_url, timeout: true) } }
      ]
    end

    def deep_check
      connection.deep_health_check = true
      mock_llm_models_response(base_url)
      yield
    end

    it "exist for every check and every code the validator can emit" do
      # A dangling binding, so the features group emits its failure codes too.
      bind_to_withdrawn_model("description_assistant", "vanished")

      scenarios.each do |setup|
        WebMock.reset!
        setup.call

        described_class.new(connection).call.results.each do |group|
          expect(I18n.t("#{group.key}.header", scope: "llm.health_checks", raise: true)).to be_present

          group.results.each do |result|
            expect(I18n.t("#{group.key}.#{result.key}", scope: "llm.health_checks", raise: true)).to be_present
            next if result.code.nil?

            context_vars = result.context&.symbolize_keys || {}
            expect(I18n.t("errors.#{result.code}", scope: "llm.health_checks", raise: true, **context_vars))
              .to be_present
          end
        end
      end
    end
  end

  describe "the settings of the text assistant", with_flag: { llm_connection: true, ai_text_actions: true } do
    let(:model_id) { "gpt-5.1" }
    let(:result) { result_for(:features, :text_assistant_settings) }

    before do
      mock_llm_models_response(base_url)
      connection.update!(default_chat_model: create(:llm_model, llm_connection: connection, external_id: model_id))
    end

    context "when the stored values fit", with_settings: { ai_text_assistant_thinking: "low" } do
      it "passes" do
        expect(result.state).to eq(:success)
      end
    end

    context "when the model does not offer the thinking effort", with_settings: { ai_text_assistant_thinking: "bogus" } do
      it "warns and names the setting and the model" do
        expect(result).to have_attributes(state: :warning, code: :text_assistant_settings_unfit)
        expect(I18n.t("llm.health_checks.errors.#{result.code}", **result.context.symbolize_keys))
          .to include(model_id, I18n.t(:setting_ai_text_assistant_thinking))
      end
    end

    context "when the model takes no custom temperature", with_settings: { ai_text_assistant_temperature: "0.4" } do
      let(:model_id) { "gpt-5" }

      it "names the default temperature and the actions with one" do
        create(:ai_text_action, label: "Shorten", temperature: 0.2)

        expect(result.context.symbolize_keys[:settings])
          .to include(I18n.t(:setting_ai_text_assistant_temperature), "Shorten")
      end
    end

    context "when the model refuses a temperature while it thinks",
            with_settings: { ai_text_assistant_thinking: "low", ai_text_assistant_temperature: "0.4" } do
      it "names the temperatures a request leaves out" do
        create(:ai_text_action, label: "Shorten", temperature: 0.2)

        expect(result).to have_attributes(state: :warning, code: :text_assistant_temperature_unused)
        expect(I18n.t("llm.health_checks.errors.#{result.code}", **result.context.symbolize_keys))
          .to include(model_id, I18n.t(:setting_ai_text_assistant_temperature), "Shorten")
      end
    end

    context "with a model nothing is known about and thinking set to none",
            with_settings: { ai_text_assistant_thinking: "none" } do
      let(:model_id) { "my-finetune-v3" }

      it "skips the check, as the value is sent and only a request could judge it" do
        expect(result.state).to eq(:skipped)
      end
    end

    context "with a model nothing is known about", with_settings: { ai_text_assistant_temperature: "0.4" } do
      let(:model_id) { "my-finetune-v3" }

      it "skips the check, as only a request could judge the value" do
        expect(result.state).to eq(:skipped)
      end
    end

    context "with the text actions switched off", with_flag: { llm_connection: true, ai_text_actions: false } do
      it "leaves the check out" do
        expect(result).to be_nil
      end
    end
  end
end
