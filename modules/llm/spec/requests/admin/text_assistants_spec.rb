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

RSpec.describe "Admin text assistant", :llm_server_helpers, :skip_csrf, :webmock,
               type: :rails_request, with_flag: { llm_connection: true, semantic_search: true },
               with_settings: { llm_features_enabled: true } do
  let(:admin) { create(:admin) }
  let(:base_url) { "https://example.com/v1" }

  def refresh_form(**fields)
    post refresh_form_text_assistant_path,
         params: { llm_feature_binding: { llm_model_id: "", **fields } },
         headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  def picker(field)
    Nokogiri::HTML(response.parsed_body.to_s).at_css("[data-test-selector='llm-feature-binding--#{field}-description_assistant']")
  end

  def offered_names(field) = JSON.parse(picker(field)["data-items"]).pluck("name")

  def selected(field) = JSON.parse(picker(field)["data-model"])&.fetch("id").presence

  describe "with the feature flag off", with_flag: { llm_connection: false } do
    let!(:provider) { create(:inference_provider, :with_models, base_url:) }
    let(:connection) { LlmConnection.current }

    before { login_as admin }

    it "does not expose the endpoints" do
      refresh_form
      expect(response).to have_http_status(:not_found)

      patch text_assistant_path,
            params: { llm_feature_binding: { llm_model_id: provider.models.find_by!(external_id: "qwen3.6-27b").id } }
      expect(response).to have_http_status(:not_found)
      expect(connection.feature_bindings).to be_empty
    end
  end

  describe "as a non-admin" do
    let!(:provider) { create(:inference_provider, :with_models, base_url:) }
    let(:connection) { LlmConnection.current }

    before { login_as create(:user) }

    it "refuses to store a model" do
      patch text_assistant_path,
            params: { llm_feature_binding: { llm_model_id: provider.models.find_by!(external_id: "qwen3.6-27b").id } }

      expect(response).to have_http_status(:forbidden)
      expect(connection.feature_bindings).to be_empty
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

    it "asks for a provider first, offering every one of them and the default",
       with_ee: %i[text_assistant], with_flag: { llm_connection: true, ai_text_actions: true } do
      get admin_text_actions_path

      expect(offered_names(:provider)).to eq([inherit_label, "A first", "Elsewhere"])
      expect(picker(:model)).to be_nil
      expect(blank_model_field["value"]).to eq("")
    end

    it "shows the provider of a bound model, and only the models of that provider",
       with_ee: %i[text_assistant], with_flag: { llm_connection: true, ai_text_actions: true } do
      create(:llm_feature_binding, feature_key: "description_assistant", llm_model: other_model)

      get admin_text_actions_path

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
      connection.update!(default_chat_model: provider.models.find_by!(external_id: "qwen3.6-27b"))

      binding = create(:llm_feature_binding, feature_key: "description_assistant", llm_model: other_model)

      refresh_form(provider_id: "", llm_model_id: other_model.id)

      expect(picker(:model)).to be_nil
      expect(blank_model_field["value"]).to eq("")

      patch text_assistant_path, params: { llm_feature_binding: { llm_model_id: "" } }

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

    it "takes a model of another provider than the default" do
      patch text_assistant_path, params: { llm_feature_binding: { llm_model_id: other_model.id } }

      expect(connection.feature_bindings.find_by!(feature_key: "description_assistant").llm_model).to eq(other_model)
    end

    it "is refused for a non-admin" do
      login_as create(:user)

      refresh_form(provider_id: provider.id)

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "PATCH /admin/text_assistant" do
    let!(:provider) { create(:inference_provider, :with_models, base_url:) }
    let(:connection) { LlmConnection.current }

    before { login_as admin }

    it "stores the chosen model" do
      patch text_assistant_path,
            params: { llm_feature_binding: { llm_model_id: provider.models.find_by!(external_id: "qwen3.6-27b").id } }

      expect(response).to redirect_to(admin_text_actions_path)
      expect(connection.feature_bindings.find_by(feature_key: "description_assistant").llm_model&.external_id)
        .to eq("qwen3.6-27b")
    end

    it "refuses a model the server does not offer" do
      withdrawn = create(:llm_model, :withdrawn, inference_provider: provider, external_id: "gone")

      patch text_assistant_path,
            params: { llm_feature_binding: { llm_model_id: withdrawn.id } }

      expect(response).to redirect_to(admin_text_actions_path)
      expect(connection.feature_bindings.find_by(feature_key: "description_assistant")).to be_nil
      expect(flash[:error]).to include("is not offered by any inference provider")
    end

    it "treats a blank choice as inheriting the default" do
      connection.update!(default_chat_model: provider.models.find_by!(external_id: "qwen3.6-27b"))

      create(:llm_feature_binding, llm_connection: connection, feature_key: "description_assistant",
                                   model_identifier: "qwen3.6-27b")

      patch text_assistant_path, params: { llm_feature_binding: { llm_model_id: "" } }

      expect(connection.feature_bindings.find_by(feature_key: "description_assistant").llm_model&.external_id).to be_nil
    end

    it "refuses a request that carries no binding" do
      create(:llm_feature_binding, llm_connection: connection, feature_key: "description_assistant",
                                   model_identifier: "qwen3.6-27b")

      patch text_assistant_path

      expect(response).to have_http_status(:bad_request)
      expect(connection.feature_bindings.find_by(feature_key: "description_assistant").llm_model&.external_id)
        .to eq("qwen3.6-27b")
    end
  end
end
