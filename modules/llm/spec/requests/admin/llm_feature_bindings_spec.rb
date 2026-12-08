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

RSpec.describe "Admin AI feature configuration", :llm_server_helpers, :skip_csrf, :webmock,
               type: :rails_request, with_flag: { llm_connection: true, semantic_search: true },
               with_settings: { llm_features_enabled: true } do
  let(:admin) { create(:admin) }
  let(:base_url) { "https://example.com/v1" }

  def refresh_form(feature_key = "description_assistant", **fields)
    post refresh_form_llm_feature_binding_path(feature_key),
         params: { llm_feature_binding: { llm_model_id: "", **fields } },
         headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  def picker(field, feature_key = "description_assistant")
    Nokogiri::HTML(response.parsed_body.to_s).at_css("[data-test-selector='llm-feature-binding--#{field}-#{feature_key}']")
  end

  def offered_names(field) = JSON.parse(picker(field)["data-items"]).pluck("name")

  def selected(field) = JSON.parse(picker(field)["data-model"])&.fetch("id").presence

  describe "with the feature flag off", with_flag: { llm_connection: false } do
    let!(:provider) { create(:inference_provider, :with_models, base_url:) }
    let(:connection) { LlmConnection.current }

    before { login_as admin }

    it "does not expose the endpoints" do
      get llm_feature_bindings_path
      expect(response).to have_http_status(:not_found)

      patch llm_feature_binding_path("description_assistant"),
            params: { llm_feature_binding: { llm_model_id: provider.models.find_by!(external_id: "qwen3.6-27b").id } }
      expect(response).to have_http_status(:not_found)
      expect(connection.feature_bindings).to be_empty
    end
  end

  describe "as a non-admin" do
    let!(:provider) { create(:inference_provider, :with_models, base_url:) }
    let(:connection) { LlmConnection.current }

    before { login_as create(:user) }

    it "refuses the page" do
      get llm_feature_bindings_path

      expect(response).to have_http_status(:forbidden)
    end

    it "refuses to store a model" do
      patch llm_feature_binding_path("description_assistant"),
            params: { llm_feature_binding: { llm_model_id: provider.models.find_by!(external_id: "qwen3.6-27b").id } }

      expect(response).to have_http_status(:forbidden)
      expect(connection.feature_bindings).to be_empty
    end
  end

  describe "GET /admin/llm_feature_bindings" do
    before { login_as admin }

    it "shows the shared header description" do
      create(:inference_provider, :with_models, base_url:)

      get llm_feature_bindings_path

      expect(response.body).to include(I18n.t("admin.llm_connections.header_description"))
    end

    it "sends the administrator to the settings while no connection is stored" do
      get llm_feature_bindings_path

      expect(response).to redirect_to(llm_connection_path)
    end

    it "sends the administrator to the settings while the features are off",
       with_settings: { llm_features_enabled: false } do
      create(:inference_provider, :with_models, base_url:)

      get llm_feature_bindings_path

      expect(response).to redirect_to(llm_connection_path)
      expect(flash[:notice]).to eq(I18n.t("admin.llm_connections.disabled_notice"))
    end

    context "with a configured connection" do
      let!(:provider) { create(:inference_provider, :with_models, base_url:) }
      let(:connection) { LlmConnection.current }

      it "lists every registered feature" do
        get llm_feature_bindings_path

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Feature configuration")
        expect(response.body).to include("Text assistant")
        expect(response.body).to include("Semantic search")
      end

      it "links the text actions in the caption when they are active",
         with_flag: { llm_connection: true, ai_text_actions: true } do
        get llm_feature_bindings_path

        expect(page).to have_link("text actions", href: admin_text_actions_path)
      end

      it "names the text actions without a link when they are inactive",
         with_flag: { llm_connection: true, ai_text_actions: false } do
        get llm_feature_bindings_path

        expect(page).to have_text("Runs the text actions users apply to work package descriptions")
        expect(page).to have_no_link("text actions")
      end

      # Semantic search is registered but not built, so it carries a flag of its
      # own. Registration alone must not put it on the tab.
      it "leaves out a feature whose own flag is off",
         with_flag: { llm_connection: true, semantic_search: false } do
        get llm_feature_bindings_path

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Text assistant")
        expect(response.body).not_to include("Semantic search")
      end

      it "offers the tabs of the LLM settings page" do
        get llm_feature_bindings_path

        expect(page).to have_css("[data-test-selector='llm-settings--tabs'] a[href='#{llm_connection_path}']")
        expect(page).to have_css("[data-test-selector='llm-settings--tabs'] a[href='#{llm_models_path}']")
        expect(page).to have_css("[data-test-selector='llm-settings--tabs'] a[href='#{llm_feature_bindings_path}']")
      end

      it "labels the model options with the display name and submits the row id" do
        model = provider.models.find_by!(external_id: "qwen3.6-27b")
        model.update!(display_name: "Qwen 3.6")

        refresh_form(provider_id: provider.id)

        expect(JSON.parse(picker(:model)["data-items"])).to include(a_hash_including("id" => model.id, "name" => "Qwen 3.6"))
      end

      it "names the default model a feature inherits" do
        default = provider.models.find_by!(external_id: "qwen3.6-27b")
        default.update!(display_name: "Qwen 3.6")
        connection.update!(default_chat_model: default)

        get llm_feature_bindings_path

        expect(response.body).to include("Use the default (Qwen 3.6 @ #{provider.title})")
      end

      context "without pgvector" do
        let(:warning) { "[data-test-selector='llm-feature-bindings--pgvector-unavailable']" }

        before { allow(OpenProject::Llm::Pgvector).to receive(:available?).and_return(false) }

        it "warns that semantic search is unavailable" do
          get llm_feature_bindings_path

          expect(page).to have_css(warning)
          expect(page).to have_link(href: OpenProject::Llm::Pgvector::DOCS_URL)
        end

        it "does not warn when semantic search is switched off",
           with_flag: { llm_connection: true, semantic_search: false } do
          get llm_feature_bindings_path

          expect(response.body).to include("Feature configuration")
          expect(page).to have_no_css(warning)
        end
      end
    end
  end

  describe "choosing a model" do
    let!(:provider) { create(:inference_provider, :with_models, title: "A first", base_url:) }
    let!(:other_provider) { create(:inference_provider, title: "Elsewhere", base_url: "https://elsewhere.example/v1") }
    let!(:other_model) { create(:llm_model, inference_provider: other_provider, external_id: "llama4-8b") }
    let(:connection) { LlmConnection.current }
    let(:inherit_label) { I18n.t("admin.llm_feature_bindings.inherit_without_default") }

    def blank_model_field
      Nokogiri::HTML(response.parsed_body.to_s).at_css("input[type='hidden'][name='llm_feature_binding[llm_model_id]']")
    end

    before { login_as admin }

    it "asks for a provider first, offering every one of them and the default" do
      get llm_feature_bindings_path

      expect(offered_names(:provider)).to eq([inherit_label, "A first", "Elsewhere"])
      expect(picker(:model)).to be_nil
      expect(blank_model_field["value"]).to eq("")
    end

    it "shows the provider of a bound model, and only the models of that provider" do
      create(:llm_feature_binding, feature_key: "description_assistant", llm_model: other_model)

      get llm_feature_bindings_path

      expect(selected(:provider)).to eq(other_provider.id)
      expect(selected(:model)).to eq(other_model.id)
      expect(offered_names(:model)).to eq([inherit_label, "llama4-8b"])
    end

    it "offers the models of a picked provider by their name alone, without saving" do
      refresh_form(provider_id: other_provider.id)

      expect(response).to have_http_status(:ok)
      expect(offered_names(:model)).to eq([inherit_label, "llama4-8b"])
      expect(connection.feature_bindings.reload).to be_empty
    end

    it "forgets a model of the provider left behind, without saving" do
      binding = create(:llm_feature_binding, feature_key: "description_assistant", llm_model: other_model)

      refresh_form(provider_id: provider.id, llm_model_id: other_model.id)

      expect(selected(:model)).to be_nil
      expect(offered_names(:model)).to include("qwen3.6-27b")
      expect(binding.reload.llm_model).to eq(other_model)
    end

    it "offers no model once no provider is picked, and saving that goes back to the default" do
      binding = create(:llm_feature_binding, feature_key: "description_assistant", llm_model: other_model)

      refresh_form(provider_id: "", llm_model_id: other_model.id)

      expect(picker(:model)).to be_nil
      expect(blank_model_field["value"]).to eq("")

      patch llm_feature_binding_path("description_assistant"), params: { llm_feature_binding: { llm_model_id: "" } }

      expect(binding.reload.llm_model).to be_nil
    end

    it "keeps a bound model listed, flagged, once it no longer qualifies" do
      binding = create(:llm_feature_binding, feature_key: "description_assistant", llm_model: other_model)
      other_model.update_columns(active: false)

      refresh_form(provider_id: other_provider.id, llm_model_id: other_model.id)

      expect(selected(:model)).to eq(other_model.id)
      expect(offered_names(:model)).to include(I18n.t("admin.llm_feature_bindings.option_unqualified", model: "llama4-8b"))
      expect(binding.reload.llm_model).to eq(other_model)
    end

    it "lets features use models of different providers" do
      patch llm_feature_binding_path("description_assistant"), params: { llm_feature_binding: { llm_model_id: other_model.id } }

      expect(connection.feature_bindings.find_by!(feature_key: "description_assistant").llm_model).to eq(other_model)
    end

    it "404s for a feature that is not registered" do
      refresh_form("nope", provider_id: provider.id)

      expect(response).to have_http_status(:not_found)
    end

    it "is refused for a non-admin" do
      login_as create(:user)

      refresh_form(provider_id: provider.id)

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "PATCH /admin/llm_feature_bindings/:id" do
    let!(:provider) { create(:inference_provider, :with_models, base_url:) }
    let(:connection) { LlmConnection.current }

    before { login_as admin }

    it "stores the chosen model" do
      patch llm_feature_binding_path("description_assistant"),
            params: { llm_feature_binding: { llm_model_id: provider.models.find_by!(external_id: "qwen3.6-27b").id } }

      expect(response).to have_http_status(:see_other)
      expect(connection.feature_bindings.find_by(feature_key: "description_assistant").llm_model&.external_id)
        .to eq("qwen3.6-27b")
    end

    it "refuses a model the server does not offer" do
      withdrawn = create(:llm_model, :withdrawn, inference_provider: provider, external_id: "gone")

      patch llm_feature_binding_path("description_assistant"),
            params: { llm_feature_binding: { llm_model_id: withdrawn.id } }

      expect(connection.feature_bindings.find_by(feature_key: "description_assistant")).to be_nil
      expect(flash[:error]).to include("is not offered by any inference provider")
    end

    it "treats a blank choice as inheriting the default" do
      create(:llm_feature_binding, llm_connection: connection, feature_key: "description_assistant",
                                   model_identifier: "qwen3.6-27b")

      patch llm_feature_binding_path("description_assistant"), params: { llm_feature_binding: { llm_model_id: "" } }

      expect(connection.feature_bindings.find_by(feature_key: "description_assistant").llm_model&.external_id).to be_nil
    end

    # The verdict that matters is the one for the model just chosen, so it is
    # fetched now rather than left unknown until the feature first runs.
    it "probes the model when the feature requires a capability" do
      request = stub_request(:post, "#{base_url}/embeddings")
                  .to_return(status: 200,
                             headers: { "Content-Type" => "application/json" },
                             body: { data: [{ embedding: [0.1, 0.2] }] }.to_json)

      patch llm_feature_binding_path("semantic_search"),
            params: { llm_feature_binding: { llm_model_id: provider.models.find_by!(external_id: "bge-m3").id } }

      expect(request).to have_been_made.twice
      verdict = provider.capability_verdicts.find_by(model_id: "bge-m3", capability: "embeddings")
      expect(verdict.state).to eq("supported")
      expect(verdict.dimensions).to eq(2)
    end

    it "does not probe for a feature that requires nothing" do
      patch llm_feature_binding_path("description_assistant"),
            params: { llm_feature_binding: { llm_model_id: provider.models.find_by!(external_id: "qwen3.6-27b").id } }

      expect(a_request(:post, "#{base_url}/embeddings")).not_to have_been_made
    end

    context "when the probe rules out a capability the feature requires" do
      let(:feature_key) { :spec_only_vision_feature }
      let(:verdict) do
        create(:llm_capability_verdict, inference_provider: provider, model_id: "qwen3.6-27b", capability: "vision",
                                        state: "unsupported", source: "probe")
      end

      before do
        OpenProject::Llm::Features.register(feature_key, kind: :chat, requires: %i[vision],
                                                         i18n_scope: "llm.features.description_assistant")
        allow(LlmConnections::DetectCapabilitiesService)
          .to receive(:new)
          .and_return(instance_double(LlmConnections::DetectCapabilitiesService,
                                      detect: ServiceResult.success(result: verdict)))
      end

      after { OpenProject::Llm::Features.all.delete(feature_key) }

      it "says that models were left out of the picker" do
        verdict

        refresh_form(feature_key, provider_id: provider.id)

        expect(CGI.unescapeHTML(response.body)).to include(I18n.t("admin.llm_feature_bindings.form.model_caption_ruled_out"))
      end

      it "says nothing of the kind once no model is ruled out" do
        verdict.destroy!

        refresh_form(feature_key, provider_id: provider.id)

        expect(CGI.unescapeHTML(response.body)).not_to include(I18n.t("admin.llm_feature_bindings.form.model_caption_ruled_out"))
      end

      it "names the capability the verdict is about" do
        patch llm_feature_binding_path(feature_key),
              params: { llm_feature_binding: { llm_model_id: provider.models.find_by!(external_id: "qwen3.6-27b").id } }

        expect(flash[:error]).to include("does not support Vision")
      end
    end

    it "refuses a request that carries no binding" do
      create(:llm_feature_binding, llm_connection: connection, feature_key: "description_assistant",
                                   model_identifier: "qwen3.6-27b")

      patch llm_feature_binding_path("description_assistant")

      expect(response).to have_http_status(:bad_request)
      expect(connection.feature_bindings.find_by(feature_key: "description_assistant").llm_model&.external_id)
        .to eq("qwen3.6-27b")
    end

    it "404s for a feature that is not registered" do
      patch llm_feature_binding_path("no_such_feature"),
            params: { llm_feature_binding: { llm_model_id: provider.models.find_by!(external_id: "qwen3.6-27b").id } }

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "the settings of the text assistant",
           with_ee: %i[text_assistant],
           with_flag: { llm_connection: true, semantic_search: true, ai_text_actions: true } do
    let!(:provider) { create(:inference_provider, :with_models, base_url:) }
    let(:connection) { LlmConnection.current }
    let(:gateway) { instance_double(AI::TextTransforms::NullGateway) }
    let(:thinking_options) { AI::TextTransforms::Gateway::ThinkingOptions.new(kind: :select, choices: ["none", "low", "high"]) }
    let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :accepted, reason: nil) }
    let(:qwen_id) { provider.models.find_by!(external_id: "qwen3.6-27b").id }
    let(:temperature_options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :range, min: 0.0, max: 2.0) }

    def setting_error(key) = I18n.t(key, scope: "activerecord.errors.models.setting.attributes.base")

    before do
      login_as admin
      allow(AI::TextTransforms::Gateway).to receive(:build).and_return(gateway)
      allow(gateway).to receive_messages(thinking_options:, check_thinking: check, temperature_options:)
    end

    it "shows the thinking effort with the model of the text assistant only" do
      get llm_feature_bindings_path

      expect(page).to have_select("llm_feature_binding[ai_text_assistant_thinking]", options: %w[Off Low High], count: 1)
      expect(page).to have_css("form[action='#{llm_feature_binding_path('description_assistant')}'] " \
                               "select[name='llm_feature_binding[ai_text_assistant_thinking]']")
    end

    context "when the stored value is not one the model offers", with_settings: { ai_text_assistant_thinking: "on" } do
      it "shows off" do
        get llm_feature_bindings_path

        expect(page).to have_select("llm_feature_binding[ai_text_assistant_thinking]", selected: "Off")
      end
    end

    context "when the model is unknown to the registry" do
      let(:thinking_options) { AI::TextTransforms::Gateway::ThinkingOptions.new(kind: :free_text, choices: []) }

      it "renders a text field" do
        get llm_feature_bindings_path

        expect(page).to have_field("llm_feature_binding[ai_text_assistant_thinking]", type: "text", with: "none")
      end
    end

    context "when the model cannot think" do
      let(:thinking_options) { AI::TextTransforms::Gateway::ThinkingOptions.new(kind: :unsupported, choices: []) }

      it "disables the setting and says why" do
        get llm_feature_bindings_path

        expect(page).to have_select("llm_feature_binding[ai_text_assistant_thinking]", disabled: true)
        expect(page).to have_text(I18n.t("admin.llm_feature_bindings.form.thinking.unsupported"))
      end
    end

    context "without the text assistant enterprise feature", with_ee: false do
      it "does not show the setting" do
        get llm_feature_bindings_path

        expect(page).to have_no_field("llm_feature_binding[ai_text_assistant_thinking]")
      end
    end

    it "shows the default temperature with the bounds of the model" do
      get llm_feature_bindings_path

      expect(page).to have_css("input[name='llm_feature_binding[ai_text_assistant_temperature]']" \
                               "[type=number][min='0.0'][max='2.0']")
    end

    context "when the model is unknown to the registry", with_settings: { ai_text_assistant_temperature: "0.3" } do
      let(:temperature_options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :free_text, min: 0.0, max: nil) }

      it "sets no upper bound, not even the stored value" do
        get llm_feature_bindings_path

        field = page.find_field("llm_feature_binding[ai_text_assistant_temperature]")
        expect(field[:max]).to be_nil
        expect(field[:min]).to eq("0.0")
      end
    end

    context "when the model takes no custom temperature" do
      let(:temperature_options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :unsupported, min: nil, max: nil) }

      it "disables the field and says why" do
        get llm_feature_bindings_path

        expect(page).to have_field("llm_feature_binding[ai_text_assistant_temperature]", disabled: true)
        expect(page).to have_text(I18n.t("admin.llm_feature_bindings.form.temperature.unsupported"))
      end
    end

    context "when the model changes to an unknown one and the stored temperature is kept",
            with_settings: { ai_text_assistant_temperature: "1.5" } do
      let(:temperature_options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :free_text, min: 0.0, max: nil) }

      it "tests the stored temperature against the new model" do
        allow(gateway).to receive(:check_temperature)
          .and_return(AI::TextTransforms::Gateway::ThinkingCheck.new(state: :rejected, reason: :refused))

        patch llm_feature_binding_path("description_assistant"), params: { llm_feature_binding: { llm_model_id: qwen_id } }

        expect(gateway).to have_received(:check_temperature).with(1.5)
        expect(flash[:error]).to include(setting_error(:ai_text_assistant_temperature_rejected))
      end
    end

    %i[range unsupported].each do |kind|
      context "when the model changes to one with a #{kind} temperature and the stored temperature is kept",
              with_settings: { ai_text_assistant_temperature: "1.5" } do
        let(:temperature_options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind:, min: 0.0, max: 1.0) }

        it "saves the model without testing the temperature" do
          patch llm_feature_binding_path("description_assistant"), params: { llm_feature_binding: { llm_model_id: qwen_id } }

          expect(flash[:notice]).to be_present
          expect(Setting.ai_text_assistant_temperature).to eq("1.5")
        end
      end
    end

    context "when the provider refuses a temperature while the model thinks" do
      let(:temperature_options) do
        AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :range, min: 0.0, max: 2.0, muted_by_thinking: true)
      end

      it "says that the temperature is not sent" do
        get llm_feature_bindings_path

        expect(page).to have_text(I18n.t("admin.llm_feature_bindings.form.temperature.muted_by_thinking"))
      end
    end

    context "when the model changes, the kept thinking effort does not fit it and the temperature changes",
            with_settings: { ai_text_assistant_thinking: "low", ai_text_assistant_temperature: "0.3" } do
      let(:thinking_options) { AI::TextTransforms::Gateway::ThinkingOptions.new(kind: :free_text, choices: []) }
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :rejected, reason: :refused) }

      it "saves none of the settings" do
        patch llm_feature_binding_path("description_assistant"),
              params: { llm_feature_binding: { llm_model_id: qwen_id, ai_text_assistant_thinking: "low",
                                               ai_text_assistant_temperature: "0.8" } }

        expect(flash[:error]).to include(setting_error(:ai_text_assistant_thinking_rejected))
        expect(Setting.ai_text_assistant_temperature).to eq("0.3")
      end
    end

    it "stores the default temperature" do
      patch llm_feature_binding_path("description_assistant"),
            params: { llm_feature_binding: { llm_model_id: "", ai_text_assistant_temperature: "0.4" } }

      expect(Setting.ai_text_assistant_temperature).to eq("0.4")
    end

    it "renders the entered temperature again with its error when it is outside the range of the model" do
      patch llm_feature_binding_path("description_assistant"),
            params: { llm_feature_binding: { llm_model_id: "", ai_text_assistant_temperature: "3" } },
            headers: { "Accept" => "text/vnd.turbo-stream.html" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("between 0.0 and 2.0")
      expect(response.body).to include('value="3"')
    end

    it "keeps the stored temperature when it is outside the range of the model" do
      patch llm_feature_binding_path("description_assistant"),
            params: { llm_feature_binding: { llm_model_id: "", ai_text_assistant_temperature: "3" } }

      expect(Setting.ai_text_assistant_temperature).to eq("")
      expect(flash[:error]).to include("between 0.0 and 2.0")
    end

    it "stores the model and the thinking effort" do
      patch llm_feature_binding_path("description_assistant"),
            params: { llm_feature_binding: { llm_model_id: qwen_id, ai_text_assistant_thinking: "high" } }

      expect(response).to have_http_status(:see_other)
      expect(connection.feature_bindings.find_by(feature_key: "description_assistant").llm_model_id).to eq(qwen_id)
      expect(Setting.ai_text_assistant_thinking).to eq("high")
      expect(flash[:notice]).to be_present
    end

    context "when the model refuses the value" do
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :rejected, reason: :refused) }

      it "keeps the model, does not store the value and says why" do
        patch llm_feature_binding_path("description_assistant"),
              params: { llm_feature_binding: { llm_model_id: qwen_id, ai_text_assistant_thinking: "bogus" } }

        expect(connection.feature_bindings.find_by(feature_key: "description_assistant").llm_model_id).to eq(qwen_id)
        expect(Setting.ai_text_assistant_thinking).to eq("none")
        expect(flash[:error]).to include(setting_error(:ai_text_assistant_thinking_rejected))
        expect(flash[:notice]).to be_nil
      end
    end

    context "when the form is sent by Turbo and the model refuses the value" do
      let(:thinking_options) { AI::TextTransforms::Gateway::ThinkingOptions.new(kind: :free_text, choices: []) }
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :rejected, reason: :refused) }

      it "renders the card again with the entered value and the error on the field" do
        patch llm_feature_binding_path("description_assistant"),
              params: { llm_feature_binding: { llm_model_id: qwen_id, ai_text_assistant_thinking: "bogus" } },
              headers: { "Accept" => "text/vnd.turbo-stream.html" }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include('target="llm-connections-feature-binding-form-component-description_assistant"')
        expect(response.body).to include(setting_error(:ai_text_assistant_thinking_rejected))
        expect(response.body).to include('value="bogus"')
        expect(Setting.ai_text_assistant_thinking).to eq("none")
      end
    end

    context "when the form is sent by Turbo with a model the server does not offer" do
      it "renders the card again with the error on the model" do
        withdrawn = create(:llm_model, :withdrawn, inference_provider: provider, external_id: "no-such-model")

        patch llm_feature_binding_path("description_assistant"),
              params: { llm_feature_binding: { llm_model_id: withdrawn.id } },
              headers: { "Accept" => "text/vnd.turbo-stream.html" }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("is not offered by any inference provider")
        expect(response.body).not_to include(I18n.t("admin.llm_feature_bindings.dangling", model: "no-such-model"))
      end
    end

    context "when the server does not offer the model" do
      let(:thinking_options) { AI::TextTransforms::Gateway::ThinkingOptions.new(kind: :free_text, choices: []) }
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :inconclusive, reason: "http_404") }

      it "shows the error on the model, not on the thinking effort" do
        patch llm_feature_binding_path("description_assistant"),
              params: { llm_feature_binding: { llm_model_id: qwen_id, ai_text_assistant_thinking: "lowx" } },
              headers: { "Accept" => "text/vnd.turbo-stream.html" }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body.scan(setting_error(:ai_text_assistant_model_not_offered)).size).to eq(1)
        expect(response.body).not_to include("thinking value could not be tested")
        expect(response.body).not_to include(setting_error(:ai_text_assistant_thinking_rejected))
      end
    end

    context "when the model changes and the stored thinking effort is kept",
            with_settings: { ai_text_assistant_thinking: "low" } do
      let(:thinking_options) { AI::TextTransforms::Gateway::ThinkingOptions.new(kind: :free_text, choices: []) }
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :rejected, reason: :refused) }

      it "tests the stored value against the new model" do
        patch llm_feature_binding_path("description_assistant"),
              params: { llm_feature_binding: { llm_model_id: qwen_id, ai_text_assistant_thinking: "low" } }

        expect(gateway).to have_received(:check_thinking).with("low").once
        expect(flash[:error]).to include(setting_error(:ai_text_assistant_thinking_rejected))
      end
    end

    context "when the model changes and the stored thinking effort is sent with spaces around it",
            with_settings: { ai_text_assistant_thinking: "low" } do
      let(:thinking_options) { AI::TextTransforms::Gateway::ThinkingOptions.new(kind: :free_text, choices: []) }
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :rejected, reason: :refused) }

      it "still tests it against the new model" do
        patch llm_feature_binding_path("description_assistant"),
              params: { llm_feature_binding: { llm_model_id: qwen_id, ai_text_assistant_thinking: " low " } }

        expect(gateway).to have_received(:check_thinking).with("low").once
        expect(flash[:error]).to include(setting_error(:ai_text_assistant_thinking_rejected))
      end
    end

    context "when the model changes and the disabled thinking field is not sent",
            with_settings: { ai_text_assistant_thinking: "low" } do
      let(:thinking_options) { AI::TextTransforms::Gateway::ThinkingOptions.new(kind: :free_text, choices: []) }
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :rejected, reason: :refused) }

      it "tests the stored value against the new model" do
        patch llm_feature_binding_path("description_assistant"), params: { llm_feature_binding: { llm_model_id: qwen_id } }

        expect(gateway).to have_received(:check_thinking).with("low").once
        expect(flash[:error]).to include(setting_error(:ai_text_assistant_thinking_rejected))
      end
    end

    context "when the model changes to one that describes its thinking controls",
            with_settings: { ai_text_assistant_thinking: "bogus" } do
      it "keeps the stored value without a test" do
        patch llm_feature_binding_path("description_assistant"), params: { llm_feature_binding: { llm_model_id: qwen_id } }

        expect(gateway).not_to have_received(:check_thinking)
        expect(flash[:notice]).to be_present
        expect(Setting.ai_text_assistant_thinking).to eq("bogus")
      end
    end

    context "when neither the model nor the thinking effort changes", with_settings: { ai_text_assistant_thinking: "low" } do
      it "does not test the value again" do
        patch llm_feature_binding_path("description_assistant"),
              params: { llm_feature_binding: { llm_model_id: "", ai_text_assistant_thinking: "low" } }

        expect(gateway).not_to have_received(:check_thinking)
        expect(flash[:notice]).to be_present
      end
    end

    context "when the test request gives no answer" do
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :inconclusive, reason: "timeout_error") }

      it "does not store the value" do
        patch llm_feature_binding_path("description_assistant"),
              params: { llm_feature_binding: { llm_model_id: "", ai_text_assistant_thinking: "low" } }

        expect(Setting.ai_text_assistant_thinking).to eq("none")
        expect(flash[:error]).to include("could not be tested because the LLM server did not answer in time")
      end
    end

    it "ignores the setting sent with another feature" do
      patch llm_feature_binding_path("semantic_search"),
            params: { llm_feature_binding: { llm_model_id: "", ai_text_assistant_thinking: "high" } }

      expect(Setting.ai_text_assistant_thinking).to eq("none")
    end
  end

  describe "the thinking effort with the models the registry describes",
           with_ee: %i[text_assistant],
           with_flag: { llm_connection: true, semantic_search: true, ai_text_actions: true } do
    let!(:provider) { create(:inference_provider, :with_models, base_url:) }
    let(:connection) { LlmConnection.current }
    let(:completions) { "#{base_url}/chat/completions" }
    let(:thinking_field) { "llm_feature_binding[ai_text_assistant_thinking]" }

    def bind(external_id)
      model = provider.models.find_by(external_id:) || create(:llm_model, inference_provider: provider, external_id:)
      create(:llm_feature_binding, llm_connection: connection, feature_key: "description_assistant", llm_model: model)
      model
    end

    def save(model, **settings)
      patch llm_feature_binding_path("description_assistant"),
            params: { llm_feature_binding: { llm_model_id: model.id, **settings } }
    end

    before { login_as admin }

    context "with a model that can turn thinking off" do
      let!(:model) { bind("gpt-5.1") }

      it "offers off as none and keeps none when the form is saved unchanged" do
        get llm_feature_bindings_path

        expect(page).to have_css("select[name='#{thinking_field}'] option[value='none'][selected]", text: "Off")

        save(model, ai_text_assistant_thinking: "none")

        expect(Setting.ai_text_assistant_thinking).to eq("none")
        expect(flash[:notice]).to be_present
      end
    end

    context "with a model that cannot turn thinking off" do
      before { bind("gpt-5") }

      it "offers the model default instead of off" do
        get llm_feature_bindings_path

        expect(page).to have_css("select[name='#{thinking_field}'] option[value=''][selected]", text: "Model default")
        expect(page).to have_no_css("select[name='#{thinking_field}'] option", text: "Off")
      end
    end

    context "when the model changes to one that cannot think", with_settings: { ai_text_assistant_thinking: "high" } do
      before { bind("gpt-5.1") }

      it "saves the model without an error and keeps the stored value" do
        save(create(:llm_model, inference_provider: provider, external_id: "gpt-4.1"))

        expect(response).to redirect_to(llm_feature_bindings_path)
        expect(flash[:notice]).to be_present
        expect(connection.feature_bindings.find_by!(feature_key: "description_assistant").llm_model.external_id)
          .to eq("gpt-4.1")
        expect(Setting.ai_text_assistant_thinking).to eq("high")
        expect(WebMock).not_to have_requested(:post, completions)
      end
    end

    context "when the model changes from one that cannot think to an unknown one",
            with_settings: { ai_text_assistant_thinking: "high" } do
      before { bind("gpt-4.1") }

      it "tests the stored value against the new model" do
        stub_request(:post, completions)
          .to_return(status: 400, headers: { "Content-Type" => "application/json" },
                     body: { error: { message: "Unsupported value: 'reasoning_effort'" } }.to_json)

        save(provider.models.find_by!(external_id: "qwen3.6-27b"))

        expect(WebMock).to(have_requested(:post, completions).with do |request|
          JSON.parse(request.body)["reasoning_effort"] == "high"
        end)
        expect(flash[:error]).to include(
          I18n.t(:ai_text_assistant_thinking_rejected, scope: "activerecord.errors.models.setting.attributes.base")
        )
      end
    end
  end
end
