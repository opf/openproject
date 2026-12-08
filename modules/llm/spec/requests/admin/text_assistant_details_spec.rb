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

RSpec.describe "Admin text assistant details", :llm_server_helpers, :skip_csrf, :webmock,
               type: :rails_request, with_ee: %i[text_assistant],
               with_flag: { llm_connection: true, ai_text_actions: true, semantic_search: true },
               with_settings: { llm_features_enabled: true } do
  let(:admin) { create(:admin) }
  let(:gateway) { instance_double(AI::TextTransforms::NullGateway) }
  let(:thinking_options) { AI::TextTransforms::Gateway::ThinkingOptions.new(kind: :select, choices: ["none", "low", "high"]) }
  let(:temperature_options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :range, min: 0.0, max: 2.0) }
  let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :accepted, reason: nil) }

  def setting_error(key) = I18n.t(key, scope: "activerecord.errors.models.setting.attributes.base")

  before do
    login_as admin
    allow(AI::TextTransforms::Gateway).to receive(:build).and_return(gateway)
    allow(gateway).to receive_messages(thinking_options:, temperature_options:, check_thinking: check,
                                       readiness: AI::TextTransforms::Gateway::Readiness.new(true, nil))
  end

  context "with a configured connection" do
    let!(:provider) { create(:inference_provider, :with_models, base_url: "https://example.com/v1") }
    let(:connection) { LlmConnection.current }
    let(:qwen_id) { provider.models.find_by!(external_id: "qwen3.6-27b").id }

    it "shows the model, the thinking effort and the default temperature above the actions" do
      get admin_text_actions_path

      details = response.body.index(I18n.t("admin.text_actions.index.assistant_details_title"))
      expect(details).to be < response.body.index(I18n.t("admin.text_actions.index.section_title"))
      expect(page).to have_css("form[action='#{llm_feature_binding_path('description_assistant')}'] " \
                               "opce-autocompleter[data-input-name='\"llm_feature_binding[provider_id]\"']")
      expect(page).to have_select("llm_feature_binding[ai_text_assistant_thinking]", options: %w[Off Low High])
      expect(page).to have_field("llm_feature_binding[ai_text_assistant_temperature]")
    end

    it "marks the provider as required and gives the fields the width of the page" do
      get admin_text_actions_path

      provider_control = page.find("[data-test-selector='llm-feature-binding--provider-description_assistant']")
                             .ancestor(".FormControl")
      expect(provider_control).to have_css(".FormControl-label-required, label span[aria-hidden='true']", text: "*")
      expect(provider_control).to have_css(".FormControl-input-width--xlarge")
    end

    it "explains the model with the caption of the text assistant" do
      create(:llm_feature_binding, llm_connection: connection, feature_key: "description_assistant",
                                   llm_model: provider.models.find_by!(external_id: "qwen3.6-27b"))

      get admin_text_actions_path

      expect(page).to have_text(OpenProject::Llm::Features[:description_assistant].caption)
    end

    it "refuses to save no model while the connection has no default" do
      patch llm_feature_binding_path("description_assistant"),
            params: { llm_feature_binding: { llm_model_id: "" } },
            headers: { "Accept" => "text/vnd.turbo-stream.html" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("can&#39;t be blank")
      expect(connection.feature_bindings.find_by(feature_key: "description_assistant")).to be_nil
    end

    it "saves the default choice while the connection has a default" do
      connection.update!(default_chat_model: provider.models.find_by!(external_id: "qwen3.6-27b"))

      patch llm_feature_binding_path("description_assistant"), params: { llm_feature_binding: { llm_model_id: "" } }

      expect(response).to redirect_to(admin_text_actions_path)
      expect(flash[:notice]).to eq(I18n.t("admin.llm_feature_bindings.update.success_text_assistant"))
    end

    it "saves and comes back to the page" do
      patch llm_feature_binding_path("description_assistant"),
            params: { llm_feature_binding: { llm_model_id: qwen_id, ai_text_assistant_thinking: "low" } }

      expect(response).to redirect_to(admin_text_actions_path)
      expect(connection.feature_bindings.find_by(feature_key: "description_assistant").llm_model_id).to eq(qwen_id)
      expect(Setting.ai_text_assistant_thinking).to eq("low")
    end

    it "tests a new default temperature against the model saved with it" do
      allow(AI::TextTransforms::Gateway).to receive(:build).and_call_original
      completions = "https://example.com/v1/chat/completions"
      stub_request(:post, completions)
        .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                   body: { choices: [{ message: { role: "assistant", content: "OK" } }] }.to_json)

      patch llm_feature_binding_path("description_assistant"),
            params: { llm_feature_binding: { llm_model_id: qwen_id, ai_text_assistant_temperature: "0.5" } }

      expect(WebMock).to(have_requested(:post, completions).once.with do |request|
        JSON.parse(request.body).values_at("model", "temperature") == ["qwen3.6-27b", 0.5]
      end)
      expect(Setting.ai_text_assistant_temperature).to eq("0.5")
    end

    context "when the stored model is no longer offered" do
      before do
        gone = create(:llm_model, :withdrawn, inference_provider: provider, external_id: "gone-model")
        connection.feature_bindings.new(feature_key: "description_assistant", llm_model: gone).save!(validate: false)
      end

      it "says so above the form and keeps the form for choosing another model" do
        get admin_text_actions_path

        expect(page).to have_text(I18n.t("admin.llm_feature_bindings.dangling", model: "gone-model"))
        expect(page).to have_css("form[action='#{llm_feature_binding_path('description_assistant')}']")
      end
    end

    it "labels the model options with the model name and submits the row id" do
      qwen = provider.models.find_by!(external_id: "qwen3.6-27b")
      qwen.update!(display_name: "Qwen 3.6")
      create(:llm_feature_binding, llm_connection: connection, feature_key: "description_assistant", llm_model: qwen)

      get admin_text_actions_path

      items = page.find("[data-test-selector='llm-feature-binding--model-description_assistant']")["data-items"]
      expect(JSON.parse(items)).to include(a_hash_including("id" => qwen_id, "name" => "Qwen 3.6"))
    end

    it "names the default model a feature inherits" do
      default = provider.models.find_by!(external_id: "qwen3.6-27b")
      default.update!(display_name: "Qwen 3.6")
      connection.update!(default_chat_model: default)

      get admin_text_actions_path

      expect(response.body).to include("Default model (Qwen 3.6 @ #{provider.title})")
    end

    context "when the stored value is not one the model offers", with_settings: { ai_text_assistant_thinking: "on" } do
      it "shows off" do
        get admin_text_actions_path

        expect(page).to have_select("llm_feature_binding[ai_text_assistant_thinking]", selected: "Off")
      end
    end

    context "when the model is unknown to the registry" do
      let(:thinking_options) { AI::TextTransforms::Gateway::ThinkingOptions.new(kind: :free_text, choices: []) }

      it "renders a text field" do
        get admin_text_actions_path

        expect(page).to have_field("llm_feature_binding[ai_text_assistant_thinking]", type: "text", with: "none")
      end
    end

    context "when the model cannot think" do
      let(:thinking_options) { AI::TextTransforms::Gateway::ThinkingOptions.new(kind: :unsupported, choices: []) }

      it "disables the setting and says why" do
        get admin_text_actions_path

        expect(page).to have_select("llm_feature_binding[ai_text_assistant_thinking]", disabled: true)
        expect(page).to have_text(I18n.t("admin.llm_feature_bindings.form.thinking.unsupported"))
      end
    end

    context "without the text assistant enterprise feature", with_ee: false do
      it "does not show the setting" do
        get admin_text_actions_path

        expect(page).to have_no_field("llm_feature_binding[ai_text_assistant_thinking]")
      end
    end

    it "shows the default temperature with the bounds of the model" do
      get admin_text_actions_path

      expect(page).to have_css("input[name='llm_feature_binding[ai_text_assistant_temperature]']" \
                               "[type=number][min='0.0'][max='2.0']")
    end

    context "when the model is unknown to the registry", with_settings: { ai_text_assistant_temperature: "0.3" } do
      let(:temperature_options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :free_text, min: 0.0, max: nil) }

      it "sets no upper bound, not even the stored value" do
        get admin_text_actions_path

        field = page.find_field("llm_feature_binding[ai_text_assistant_temperature]")
        expect(field[:max]).to be_nil
        expect(field[:min]).to eq("0.0")
      end
    end

    context "when the model takes no custom temperature" do
      let(:temperature_options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :unsupported, min: nil, max: nil) }

      it "disables the field and says why" do
        get admin_text_actions_path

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
      context "when the model changes to one with a #{kind} temperature and the stored temperature is kept" do
        before do
          Setting.ai_text_assistant_temperature = "1.5"
        end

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
        get admin_text_actions_path

        expect(page).to have_text(I18n.t("admin.llm_feature_bindings.form.temperature.muted_by_thinking"))
      end
    end

    context "when the model changes, the kept thinking effort does not fit it and the temperature changes" do
      before do
        Setting.ai_text_assistant_thinking = "low"
        Setting.ai_text_assistant_temperature = "0.3"
      end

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
      connection.update!(default_chat_model: provider.models.find_by!(external_id: "qwen3.6-27b"))

      patch llm_feature_binding_path("description_assistant"),
            params: { llm_feature_binding: { llm_model_id: "", ai_text_assistant_temperature: "0.4" } }

      expect(Setting.ai_text_assistant_temperature).to eq("0.4")
    end

    it "renders the entered temperature again with its error when it is outside the range of the model" do
      connection.update!(default_chat_model: provider.models.find_by!(external_id: "qwen3.6-27b"))

      patch llm_feature_binding_path("description_assistant"),
            params: { llm_feature_binding: { llm_model_id: "", ai_text_assistant_temperature: "3" } },
            headers: { "Accept" => "text/vnd.turbo-stream.html" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("between 0.0 and 2.0")
      expect(response.body).to include('value="3"')
    end

    it "keeps the stored temperature when it is outside the range of the model" do
      connection.update!(default_chat_model: provider.models.find_by!(external_id: "qwen3.6-27b"))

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

      it "renders the section again with the entered value and the error on the field" do
        patch llm_feature_binding_path("description_assistant"),
              params: { llm_feature_binding: { llm_model_id: qwen_id, ai_text_assistant_thinking: "bogus" } },
              headers: { "Accept" => "text/vnd.turbo-stream.html" }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include('target="llm-text-assistant-details-description_assistant"')
        expect(response.body).to include(setting_error(:ai_text_assistant_thinking_rejected))
        expect(response.body).to include('value="bogus"')
        expect(Setting.ai_text_assistant_thinking).to eq("none")
      end
    end

    context "when the form is sent by Turbo with a model the server does not offer" do
      it "renders the section again with the error on the model" do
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

    context "when the model changes to one that describes its thinking controls" do
      before do
        Setting.ai_text_assistant_thinking = "bogus"
      end

      it "keeps the stored value without a test" do
        patch llm_feature_binding_path("description_assistant"), params: { llm_feature_binding: { llm_model_id: qwen_id } }

        expect(gateway).not_to have_received(:check_thinking)
        expect(flash[:notice]).to be_present
        expect(Setting.ai_text_assistant_thinking).to eq("bogus")
      end
    end

    context "when neither the model nor the thinking effort changes", with_settings: { ai_text_assistant_thinking: "low" } do
      it "does not test the value again" do
        connection.update!(default_chat_model: provider.models.find_by!(external_id: "qwen3.6-27b"))

        patch llm_feature_binding_path("description_assistant"),
              params: { llm_feature_binding: { llm_model_id: "", ai_text_assistant_thinking: "low" } }

        expect(gateway).not_to have_received(:check_thinking)
        expect(flash[:notice]).to be_present
      end
    end

    context "when the test request gives no answer" do
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :inconclusive, reason: "timeout_error") }

      it "does not store the value" do
        connection.update!(default_chat_model: provider.models.find_by!(external_id: "qwen3.6-27b"))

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

  context "when the LLM features are switched off", with_settings: { llm_features_enabled: false } do
    before { create(:inference_provider, :with_models, base_url: "https://example.com/v1") }

    it "does not show the section" do
      get admin_text_actions_path

      expect(response.body).not_to include(I18n.t("admin.text_actions.index.assistant_details_title"))
    end
  end

  describe "the thinking effort with the models the registry describes" do
    let!(:provider) { create(:inference_provider, :with_models, base_url: "https://example.com/v1") }
    let(:connection) { LlmConnection.current }
    let(:completions) { "https://example.com/v1/chat/completions" }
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

    before { allow(AI::TextTransforms::Gateway).to receive(:build).and_call_original }

    context "with a model that can turn thinking off" do
      let!(:model) { bind("gpt-5.1") }

      it "offers off as none and keeps none when the form is saved unchanged" do
        get admin_text_actions_path

        expect(page).to have_css("select[name='#{thinking_field}'] option[value='none'][selected]", text: "Off")

        save(model, ai_text_assistant_thinking: "none")

        expect(Setting.ai_text_assistant_thinking).to eq("none")
        expect(flash[:notice]).to be_present
      end
    end

    context "with a model that cannot turn thinking off" do
      before { bind("gpt-5") }

      it "offers the model default instead of off" do
        get admin_text_actions_path

        expect(page).to have_css("select[name='#{thinking_field}'] option[value=''][selected]", text: "Model default")
        expect(page).to have_no_css("select[name='#{thinking_field}'] option", text: "Off")
      end
    end

    context "when the model changes to one that cannot think" do
      before do
        Setting.ai_text_assistant_thinking = "high"
        bind("gpt-5.1")
      end

      it "saves the model without an error and keeps the stored value" do
        save(create(:llm_model, inference_provider: provider, external_id: "gpt-4.1"))

        expect(response).to redirect_to(admin_text_actions_path)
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
        expect(flash[:error]).to include(setting_error(:ai_text_assistant_thinking_rejected))
      end
    end
  end
end
