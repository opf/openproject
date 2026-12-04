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
               with_flag: { llm_connection: true, ai_text_actions: true },
               with_settings: { llm_features_enabled: true } do
  let(:admin) { create(:admin) }
  let(:gateway) { instance_double(AI::TextTransforms::NullGateway) }
  let(:thinking_options) { AI::TextTransforms::Gateway::ThinkingOptions.new(kind: :select, choices: ["", "low", "high"]) }
  let(:temperature_options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :range, min: 0.0, max: 2.0) }
  let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :accepted, reason: nil) }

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
                               "opce-autocompleter[data-input-name='\"llm_feature_binding[llm_model_id]\"']")
      expect(page).to have_select("llm_feature_binding[ai_text_assistant_thinking]", options: %w[Off Low High])
      expect(page).to have_field("llm_feature_binding[ai_text_assistant_temperature]")
      expect(page).to have_field("return_to", type: :hidden, with: "text_actions")
    end

    it "saves through the feature configuration and comes back to the page" do
      patch llm_feature_binding_path("description_assistant"),
            params: { return_to: "text_actions",
                      llm_feature_binding: { llm_model_id: qwen_id, ai_text_assistant_thinking: "low" } }

      expect(response).to redirect_to(admin_text_actions_path)
      expect(connection.feature_bindings.find_by(feature_key: "description_assistant").llm_model_id).to eq(qwen_id)
      expect(Setting.ai_text_assistant_thinking).to eq("low")
    end

    it "tests a new default temperature against the model saved with it" do
      allow(AI::TextTransforms::Gateway).to receive(:build).and_call_original
      completions = stub_request(:post, "https://example.com/v1/chat/completions")
        .with { |request| JSON.parse(request.body).values_at("model", "temperature") == ["qwen3.6-27b", 0.5] }
        .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                   body: { choices: [{ message: { role: "assistant", content: "OK" } }] }.to_json)

      patch llm_feature_binding_path("description_assistant"),
            params: { return_to: "text_actions",
                      llm_feature_binding: { llm_model_id: qwen_id, ai_text_assistant_temperature: "0.5" } }

      expect(completions).to have_been_requested.once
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

    context "when the form is sent by Turbo and the model refuses the value" do
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :rejected, reason: :refused) }

      it "renders the section again with the error on the field" do
        patch llm_feature_binding_path("description_assistant"),
              params: { return_to: "text_actions",
                        llm_feature_binding: { llm_model_id: "", ai_text_assistant_thinking: "high" } },
              headers: { "Accept" => "text/vnd.turbo-stream.html" }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include('target="llm-connections-text-assistant-details-component-description_assistant"')
        expect(response.body).to include(I18n.t(:ai_text_assistant_thinking_rejected,
                                                scope: "activerecord.errors.models.setting.attributes.base"))
        expect(response.body).to include('name="return_to"')
        expect(response.body).not_to include("Runs the [text actions]")
      end
    end

    it "goes back to the feature configuration for any other return target" do
      patch llm_feature_binding_path("description_assistant"),
            params: { return_to: "https://example.com", llm_feature_binding: { llm_model_id: "" } }

      expect(response).to redirect_to(llm_feature_bindings_path)
    end
  end

  context "when the LLM features are switched off", with_settings: { llm_features_enabled: false } do
    before { create(:inference_provider, :with_models, base_url: "https://example.com/v1") }

    it "does not show the section" do
      get admin_text_actions_path

      expect(response.body).not_to include(I18n.t("admin.text_actions.index.assistant_details_title"))
    end
  end
end
