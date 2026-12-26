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

RSpec.describe "Admin semantic indexes", :skip_csrf,
               type: :rails_request, with_ee: %i[semantic_search],
               with_flag: { llm_connection: true, semantic_search: true },
               with_settings: { llm_features_enabled: true } do
  include_context "with an embedding model offered"

  shared_let(:admin) { create(:admin) }

  let(:turbo_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }
  let(:embedding_model) { provider.models.find_by!(external_id: "bge-m3") }
  let(:chat_model) { provider.models.find_by!(external_id: "qwen3.6-27b") }
  let(:valid_params) do
    { semantic_index: { title: "Nomic small", description: "Trial", llm_model_id: embedding_model.id,
                        embedding_vector_dimensions: 768, context_token_length: 2048, batch_size: 50 } }
  end

  before { login_as admin }

  describe "with the semantic search flag off", with_flag: { llm_connection: true, semantic_search: false } do
    it "does not expose the endpoints" do
      get new_dialog_semantic_indexes_path
      expect(response).to have_http_status(:not_found)

      post semantic_indexes_path, params: valid_params
      expect(response).to have_http_status(:not_found)
      expect(SemanticIndex.count).to eq(0)
    end
  end

  describe "with the LLM features switched off", with_settings: { llm_features_enabled: false } do
    it "redirects the actions to the LLM settings without creating" do
      get new_dialog_semantic_indexes_path
      expect(response).to redirect_to(llm_connection_path)
      expect(flash[:notice]).to eq(I18n.t("admin.llm_connections.disabled_notice"))

      expect { post semantic_indexes_path, params: valid_params }.not_to change(SemanticIndex, :count)
      expect(response).to redirect_to(llm_connection_path)
    end
  end

  describe "with the semantic search flag on but pgvector unavailable" do
    before { allow(OpenProject::Llm::Pgvector).to receive(:available?).and_return(false) }

    it "shows the box below the pgvector warning" do
      create(:semantic_index, title: "Qwen3 baseline")

      get semantic_search_path

      expect(page).to have_test_selector("llm-semantic-search--pgvector-unavailable")
      expect(page).to have_test_selector("llm-semantic-index--box", text: "Qwen3 baseline")
    end

    it "creates the semantic index" do
      post semantic_indexes_path, params: valid_params

      expect(response).to redirect_to(semantic_search_path)
      expect(SemanticIndex.sole).to have_attributes(title: "Nomic small")
      expect(SemanticIndex.sole.status).to eq("not_indexed")
    end
  end

  context "without an enterprise token", with_ee: false do
    it "redirects the dialogs to the semantic search page" do
      get new_dialog_semantic_indexes_path

      expect(response).to redirect_to(semantic_search_path)
    end

    it "redirects the write actions to the semantic search page without creating" do
      expect { post semantic_indexes_path, params: valid_params }.not_to change(SemanticIndex, :count)

      expect(response).to redirect_to(semantic_search_path)
    end
  end

  describe "as a non-admin" do
    before { login_as create(:user) }

    it "refuses to create an semantic index" do
      post semantic_indexes_path, params: valid_params

      expect(response).to have_http_status(:forbidden)
      expect(SemanticIndex.count).to eq(0)
    end

    it "refuses to toggle automatic indexing" do
      semantic_index = create(:semantic_index)

      post toggle_automatic_indexing_semantic_index_path(semantic_index)

      expect(response).to have_http_status(:forbidden)
      expect(semantic_index.reload.automatic_updates).to be(true)
    end
  end

  describe "GET /admin/semantic_search" do
    it "lists the semantic indexes" do
      create(:semantic_index, title: "Qwen3 baseline")

      get semantic_search_path

      expect(response).to have_http_status(:ok)
      expect(page).to have_test_selector("llm-semantic-index--box", text: "Qwen3 baseline")
      expect(page).to have_test_selector("llm-semantic-index--box",
                                         text: I18n.t("admin.semantic_indexes.states.not_indexed"))
      expect(page).to have_test_selector("llm-semantic-index--new-button")
    end

    it "marks semantic indexes with automatic updates disabled in the automatic indexing column" do
      create(:semantic_index, title: "Qwen3 baseline", automatic_updates: false)

      get semantic_search_path

      expect(page).to have_test_selector("llm-semantic-index--box",
                                         text: I18n.t("admin.semantic_indexes.automatic_indexing.disabled"))
    end

    it "shows an empty state while no semantic index exists" do
      get semantic_search_path

      expect(page).to have_test_selector("llm-semantic-index--box",
                                         text: I18n.t("admin.semantic_indexes.box.empty_title"))
      expect(page).to have_test_selector("llm-semantic-index--box",
                                         text: I18n.t("admin.semantic_indexes.box.empty_description"))
      expect(page).to have_no_test_selector("semantic-search-llm-disabled-banner")
    end

    it "lists the page in the sidebar between the text assistant and MCP",
       with_flag: { llm_connection: true, semantic_search: true, ai_text_actions: true } do
      get semantic_search_path

      hrefs = page.all("#main-menu a").map { URI(it["href"]).path }
      expect(hrefs.index(semantic_search_path))
        .to be_between(hrefs.index(admin_text_actions_path), hrefs.index(mcp_configurations_path))
    end

    context "without an enterprise token", with_ee: false do
      it "renders the enterprise banner instead of the semantic indexes" do
        create(:semantic_index, title: "Qwen3 baseline")

        get semantic_search_path

        expect(response).to have_http_status(:ok)
        expect(page).to have_test_selector("op-enterprise-banner")
        expect(page).to have_css(".op-enterprise-banner h2", text: "Semantic search")
        expect(page).to have_text(I18n.t("ee.upsell.semantic_search.description"))
        expect(page).to have_text(/Available starting with the .*Professional/)
        expect(page).to have_no_test_selector("llm-semantic-index--box")
        expect(page).to have_css("[data-name='semantic_search'] .upsell-colored")
      end
    end

    it "shows the feature caption in the page header" do
      get semantic_search_path

      expect(response.body).to include(I18n.t("llm.features.semantic_search.caption"))
    end

    it "does not exist without the semantic search flag", with_flag: { llm_connection: true, semantic_search: false } do
      get semantic_search_path

      expect(response).to have_http_status(:not_found)
    end

    context "when the LLM features are switched off", with_settings: { llm_features_enabled: false } do
      it "renders the page with a disabled warning instead of redirecting to the LLM connection settings" do
        get semantic_search_path

        expect(response).to have_http_status(:ok)
        expect(page).to have_test_selector("semantic-search-llm-disabled-banner")
        expect(page).to have_link(I18n.t("admin.semantic_searches.show.llm_disabled_button"), href: llm_connection_path)
        expect(page).to have_no_test_selector("llm-semantic-index--box")
      end

      context "without an enterprise token", with_ee: false do
        it "renders the enterprise banner" do
          get semantic_search_path

          expect(response).to have_http_status(:ok)
          expect(page).to have_test_selector("op-enterprise-banner")
          expect(page).to have_no_test_selector("llm-semantic-index--box")
          expect(page).to have_no_test_selector("semantic-search-llm-disabled-banner")
        end
      end
    end
  end

  describe "GET new_dialog" do
    it "offers only embedding models" do
      get new_dialog_semantic_indexes_path, headers: turbo_headers

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("admin.semantic_indexes.dialog.new_title"))

      items = Nokogiri::HTML(response.parsed_body).at_css("[data-test-selector='llm-semantic-index--model']")["data-items"]
      expect(JSON.parse(items).pluck("name")).to contain_exactly("bge-m3")
    end
  end

  describe "POST refresh_form" do
    let(:refreshed) { Nokogiri::HTML(response.parsed_body) }

    def field_value(attribute)
      refreshed.at_css("input[name='semantic_index[#{attribute}]']")["value"]
    end

    before { embedding_model.update!(embedding_vector_dimensions: 1024) }

    it "fills in what the chosen model knows, without saving" do
      post refresh_form_semantic_indexes_path,
           params: { semantic_index: { title: "Docs", llm_model_id: embedding_model.id, prefilled_from_model_id: "",
                                       context_token_length: "", embedding_vector_dimensions: "" } },
           headers: turbo_headers

      expect(response).to have_http_status(:ok)
      expect(field_value(:title)).to eq("Docs")
      expect(field_value(:context_token_length)).to eq("8192")
      expect(field_value(:embedding_vector_dimensions)).to eq("1024")
      expect(field_value(:prefilled_from_model_id)).to eq(embedding_model.id.to_s)
      expect(SemanticIndex.count).to eq(0)
    end

    it "keeps a typed value" do
      post refresh_form_semantic_indexes_path,
           params: { semantic_index: { llm_model_id: embedding_model.id, prefilled_from_model_id: "",
                                       context_token_length: "", embedding_vector_dimensions: "512" } },
           headers: turbo_headers

      expect(field_value(:embedding_vector_dimensions)).to eq("512")
    end

    it "does not save an existing semantic index" do
      semantic_index = create(:semantic_index, title: "Qwen3 baseline")

      post refresh_form_semantic_index_path(semantic_index),
           params: { semantic_index: { title: "Changed", llm_model_id: embedding_model.id } },
           headers: turbo_headers

      expect(field_value(:title)).to eq("Changed")
      expect(semantic_index.reload.title).to eq("Qwen3 baseline")
    end

    context "with a second provider" do
      let!(:other_provider) { create(:inference_provider, title: "Z elsewhere", base_url: "https://elsewhere.example/v1") }
      let!(:other_model) do
        create(:llm_model, inference_provider: other_provider, external_id: "nomic-embed",
                           admin_context_window: 2048, embedding_vector_dimensions: 768)
      end

      def picker(field) = refreshed.at_css("[data-test-selector='llm-semantic-index--#{field}']")

      def offered_names(field) = JSON.parse(picker(field)["data-items"]).pluck("name")

      def selected(field) = JSON.parse(picker(field)["data-model"])&.fetch("id").presence

      def refresh(semantic_index: nil, **fields)
        path = semantic_index ? refresh_form_semantic_index_path(semantic_index) : refresh_form_semantic_indexes_path

        post path, params: { semantic_index: { title: "Docs", llm_model_id: "", prefilled_from_model_id: "", **fields } },
                   headers: turbo_headers
      end

      before do
        create(:llm_capability_verdict, inference_provider: other_provider, model_id: "nomic-embed",
                                        capability: "embeddings", state: "supported", source: "probe")
      end

      it "opens on the first provider by title, offering every one of them and no blank" do
        get new_dialog_semantic_indexes_path, headers: turbo_headers

        expect(offered_names(:provider)).to eq([provider.title, "Z elsewhere"])
        expect(selected(:provider)).to eq(provider.id)
        expect(offered_names(:model)).to eq(["bge-m3"])
      end

      it "offers the models of a picked provider" do
        refresh(provider_id: other_provider.id, context_token_length: "", embedding_vector_dimensions: "")

        expect(selected(:provider)).to eq(other_provider.id)
        expect(offered_names(:model)).to eq(["nomic-embed"])
        expect(selected(:model)).to be_nil
      end

      it "forgets a model of the provider left behind, with what it filled in, and keeps what was typed" do
        refresh(provider_id: other_provider.id, llm_model_id: embedding_model.id, prefilled_from_model_id: embedding_model.id,
                context_token_length: "8192", embedding_vector_dimensions: "512")

        expect(selected(:model)).to be_nil
        expect(field_value(:context_token_length)).to be_nil
        expect(field_value(:embedding_vector_dimensions)).to eq("512")
        expect(field_value(:prefilled_from_model_id)).to be_nil
      end

      it "fills in from the model chosen after that" do
        refresh(provider_id: other_provider.id, llm_model_id: other_model.id, prefilled_from_model_id: "",
                context_token_length: "", embedding_vector_dimensions: "512")

        expect(selected(:model)).to eq(other_model.id)
        expect(field_value(:context_token_length)).to eq("2048")
        expect(field_value(:embedding_vector_dimensions)).to eq("512")
        expect(field_value(:prefilled_from_model_id)).to eq(other_model.id.to_s)
      end

      it "stays on the picked provider when a save fails" do
        post semantic_indexes_path,
             params: { semantic_index: valid_params[:semantic_index].merge(llm_model_id: "", provider_id: other_provider.id) },
             headers: turbo_headers

        expect(response).to have_http_status(:unprocessable_content)
        expect(selected(:provider)).to eq(other_provider.id)
        expect(offered_names(:model)).to eq(["nomic-embed"])
      end

      describe "an indexed semantic index" do
        let!(:semantic_index) do
          create(:semantic_index, :ready, title: "Docs", llm_model: embedding_model,
                                          context_token_length: 4096, embedding_vector_dimensions: 1536)
        end

        it "shows the models of another provider, keeping its numbers" do
          refresh(semantic_index:, provider_id: other_provider.id, llm_model_id: embedding_model.id)

          expect(offered_names(:model)).to eq(["nomic-embed"])
          expect(selected(:model)).to be_nil
          expect(field_value(:context_token_length)).to eq("4096")
          expect(field_value(:embedding_vector_dimensions)).to eq("1536")
          expect(semantic_index.reload.llm_model).to eq(embedding_model)
        end

        it "fills in nothing when a model is picked" do
          refresh(semantic_index:, provider_id: other_provider.id, llm_model_id: other_model.id)

          expect(selected(:model)).to eq(other_model.id)
          expect(field_value(:context_token_length)).to eq("4096")
          expect(field_value(:embedding_vector_dimensions)).to eq("1536")
        end

        it "moves to a model of another provider, keeping its numbers" do
          patch semantic_index_path(semantic_index),
                params: { semantic_index: { title: "Docs", provider_id: other_provider.id, llm_model_id: other_model.id } }

          expect(response).to redirect_to(semantic_search_path)
          expect(semantic_index.reload)
            .to have_attributes(llm_model: other_model, context_token_length: 4096, embedding_vector_dimensions: 1536)
        end
      end
    end

    context "with a model whose custom dimensions support is unknown" do
      let(:detection) { instance_double(LlmConnections::DetectCapabilitiesService, detect_dimensions: nil) }

      before do
        allow(LlmConnections::DetectCapabilitiesService).to receive(:new).and_return(detection)
      end

      it "probes the model before filling in its dimensions" do
        provider.capability_verdicts.find_by!(model_id: "bge-m3", capability: "custom_dimensions").destroy!

        post refresh_form_semantic_indexes_path, params: valid_params, headers: turbo_headers

        expect(detection).to have_received(:detect_dimensions).with("bge-m3")
      end

      it "does not probe a model whose support is known" do
        post refresh_form_semantic_indexes_path, params: valid_params, headers: turbo_headers

        expect(detection).not_to have_received(:detect_dimensions)
      end
    end

    it "caps the prefilled dimensions at the storable maximum when the model's vectors are larger" do
      embedding_model.update!(embedding_vector_dimensions: nil)
      provider.capability_verdicts.find_by!(model_id: "bge-m3", capability: "embeddings")
              .update!(detail: { "dimensions" => WorkPackageEmbedding::DIMENSIONS + 96 })

      post refresh_form_semantic_indexes_path,
           params: { semantic_index: { llm_model_id: embedding_model.id, prefilled_from_model_id: "",
                                       context_token_length: "", embedding_vector_dimensions: "" } },
           headers: turbo_headers

      expect(field_value(:embedding_vector_dimensions)).to eq(WorkPackageEmbedding::DIMENSIONS.to_s)
    end

    it "fixes the dimensions of a model without custom dimensions support" do
      provider.capability_verdicts.find_by!(model_id: "bge-m3", capability: "custom_dimensions")
                .update!(state: "unsupported")

      post refresh_form_semantic_indexes_path,
           params: { semantic_index: { llm_model_id: embedding_model.id, prefilled_from_model_id: "",
                                       context_token_length: "", embedding_vector_dimensions: "512" } },
           headers: turbo_headers

      field = refreshed.at_css("input[name='semantic_index[embedding_vector_dimensions]']")
      expect(field["value"]).to eq("1024")
      expect(field["readonly"]).to be_present
      expect(refreshed.text).to include(I18n.t("admin.semantic_indexes.form.dimensions_fixed_caption"))
    end

    it "is refused for a non-admin" do
      login_as create(:user)

      post refresh_form_semantic_indexes_path, params: valid_params, headers: turbo_headers

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "POST /admin/semantic_indexes" do
    it "creates the semantic index and returns to the semantic search page" do
      post semantic_indexes_path, params: valid_params

      expect(response).to redirect_to(semantic_search_path)
      expect(SemanticIndex.sole).to have_attributes(title: "Nomic small", llm_model: embedding_model,
                                                    embedding_vector_dimensions: 768,
                                                    context_token_length: 2048,
                                                    batch_size: 50)
      expect(SemanticIndex.sole).to be_active
      expect(SemanticIndex.sole.status).to eq("not_indexed")
    end

    it "takes the model's own dimensions for a model without custom dimensions support" do
      provider.capability_verdicts.find_by!(model_id: "bge-m3", capability: "custom_dimensions")
                .update!(state: "unsupported")
      embedding_model.update!(embedding_vector_dimensions: 1024)

      post semantic_indexes_path, params: { semantic_index: valid_params[:semantic_index].except(:embedding_vector_dimensions) }

      expect(SemanticIndex.sole).to have_attributes(embedding_vector_dimensions: 1024, send_dimensions: false)
    end

    it "re-renders the form with errors" do
      post semantic_indexes_path, params: { semantic_index: valid_params[:semantic_index].merge(llm_model_id: chat_model.id) },
                                  headers: turbo_headers

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(I18n.t("activerecord.errors.models.semantic_index.attributes.llm_model_id.not_offered"))
      expect(SemanticIndex.count).to eq(0)
    end

    context "with automatic updates", with_good_job_batches: [Llm::IndexWorkPackagesJob] do
      def index_jobs
        GoodJob::Job.where(job_class: Llm::IndexWorkPackagesJob.name,
                           concurrency_key: Llm::IndexWorkPackagesJob.concurrency_key(SemanticIndex.sole.id))
      end

      it "creates the semantic index with automatic updates enabled by default and schedules an indexing job" do
        post semantic_indexes_path, params: valid_params

        expect(response).to redirect_to(semantic_search_path)
        expect(SemanticIndex.sole.automatic_updates).to be(true)
        expect(index_jobs.map { it.serialized_params["arguments"] }).to eq([[SemanticIndex.sole.id]])
      end

      it "creates the semantic index with automatic updates disabled and schedules no indexing job" do
        post semantic_indexes_path, params: { semantic_index: valid_params[:semantic_index].merge(automatic_updates: "0") }

        expect(response).to redirect_to(semantic_search_path)
        expect(SemanticIndex.sole.automatic_updates).to be(false)
        expect(index_jobs).to be_empty
      end
    end
  end

  describe "existing semantic index" do
    let!(:semantic_index) { create(:semantic_index, title: "Qwen3 baseline") }

    it "renders the edit dialog" do
      get edit_dialog_semantic_index_path(semantic_index), headers: turbo_headers

      expect(response).to have_http_status(:ok)
      expect(response.body)
        .to include(CGI.escapeHTML(I18n.t("admin.semantic_indexes.dialog.edit_title", title: semantic_index.title)))
    end

    it "says in the edit dialog that the numbers are fixed" do
      get edit_dialog_semantic_index_path(semantic_index), headers: turbo_headers

      expect(response.body).to include(CGI.escapeHTML(I18n.t("admin.semantic_indexes.form.fixed_parameters")))
    end

    it "updates the semantic index" do
      patch semantic_index_path(semantic_index),
            params: { semantic_index: { title: "Qwen3 production", description: "Production index" } }

      expect(response).to redirect_to(semantic_search_path)
      expect(semantic_index.reload).to have_attributes(title: "Qwen3 production", description: "Production index")
    end

    it "updates the embedding batch size" do
      patch semantic_index_path(semantic_index),
            params: { semantic_index: { batch_size: 10 } }

      expect(response).to redirect_to(semantic_search_path)
      expect(semantic_index.reload.batch_size).to eq(10)
    end

    it "moves the semantic index to another embedding model, keeping its state" do
      other_model = create(:llm_model, inference_provider: provider, external_id: "bge-m3-elsewhere")
      provider.capability_verdicts.create!(model_id: other_model.external_id, capability: "embeddings",
                                           state: "supported", source: "probe", checked_at: Time.current)
      create(:work_package_embedding, semantic_index:)

      patch semantic_index_path(semantic_index), params: { semantic_index: { llm_model_id: other_model.id } }

      expect(response).to redirect_to(semantic_search_path)
      expect(semantic_index.reload).to have_attributes(llm_model: other_model, status: "ready")
    end

    it "refuses to change the parameters" do
      patch semantic_index_path(semantic_index),
            params: { semantic_index: { context_token_length: 4096 } },
            headers: turbo_headers

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(CGI.escapeHTML(I18n.t("admin.semantic_indexes.form.fixed_parameters")))
      expect(semantic_index.reload.context_token_length).to eq(8192)
    end

    it "enables or disables automatic updates" do
      patch semantic_index_path(semantic_index),
            params: { semantic_index: { automatic_updates: "0" } }

      expect(response).to redirect_to(semantic_search_path)
      expect(semantic_index.reload.automatic_updates).to be(false)

      patch semantic_index_path(semantic_index),
            params: { semantic_index: { automatic_updates: "1" } }

      expect(semantic_index.reload.automatic_updates).to be(true)
    end

    it "renders the deletion dialog" do
      get deletion_dialog_semantic_index_path(semantic_index), headers: turbo_headers

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("admin.semantic_indexes.destroy.heading", title: semantic_index.title))
    end

    it "deletes the semantic index" do
      delete semantic_index_path(semantic_index)

      expect(response).to redirect_to(semantic_search_path)
      expect(SemanticIndex.count).to eq(0)
    end
  end

  describe "the list on the semantic search page" do
    let!(:semantic_index) { create(:semantic_index, title: "Docs") }

    it "names the inference provider of each semantic index next to its model" do
      get semantic_search_path

      row = page.find("[data-test-selector='llm-semantic-index--row-#{semantic_index.id}']")
      expect(row).to have_text(semantic_index.llm_model.inference_provider.title)
      expect(row).to have_text(semantic_index.llm_model.external_id)
    end
  end

  describe "automatic indexing toggle" do
    let!(:semantic_index) { create(:semantic_index, title: "Qwen3 baseline") }

    it "offers disabling automatic indexing in the action menu" do
      get semantic_search_path

      expect(page).to have_test_selector("llm-semantic-index--disable-automatic-indexing-#{semantic_index.id}",
                                         text: I18n.t("admin.semantic_indexes.menu.disable_automatic_indexing"))
    end

    context "when automatic indexing is disabled" do
      before { semantic_index.update!(automatic_updates: false) }

      it "offers enabling automatic indexing in the action menu" do
        get semantic_search_path

        expect(page).to have_test_selector("llm-semantic-index--enable-automatic-indexing-#{semantic_index.id}",
                                           text: I18n.t("admin.semantic_indexes.menu.enable_automatic_indexing"))
      end
    end

    describe "POST toggle_automatic_indexing", with_good_job_batches: [Llm::IndexWorkPackagesJob] do
      def index_jobs
        GoodJob::Job.where(job_class: Llm::IndexWorkPackagesJob.name,
                           concurrency_key: Llm::IndexWorkPackagesJob.concurrency_key(semantic_index.id))
      end

      it "disables automatic indexing without scheduling an indexing job" do
        post toggle_automatic_indexing_semantic_index_path(semantic_index)

        expect(response).to redirect_to(semantic_search_path)
        expect(flash[:notice])
          .to eq(I18n.t("admin.semantic_indexes.toggle_automatic_indexing.disabled", title: semantic_index.title))
        expect(semantic_index.reload.automatic_updates).to be(false)
        expect(index_jobs).to be_empty
      end

      it "enables automatic indexing and schedules an indexing job for the index" do
        semantic_index.update!(automatic_updates: false)

        post toggle_automatic_indexing_semantic_index_path(semantic_index)

        expect(response).to redirect_to(semantic_search_path)
        expect(flash[:notice])
          .to eq(I18n.t("admin.semantic_indexes.toggle_automatic_indexing.enabled", title: semantic_index.title))
        expect(semantic_index.reload.automatic_updates).to be(true)
        expect(index_jobs.map { it.serialized_params["arguments"] }).to eq([[semantic_index.id]])
      end

      context "with an ongoing indexing run" do
        let!(:semantic_index) { create(:semantic_index, :indexing, title: "Qwen3 baseline") }

        it "disabling automatic indexing discards the ongoing indexing jobs" do
          post toggle_automatic_indexing_semantic_index_path(semantic_index)

          expect(response).to redirect_to(semantic_search_path)
          expect(semantic_index.reload.automatic_updates).to be(false)
          expect(semantic_index).not_to be_indexing
          expect(semantic_index.indexing_batch.jobs.unfinished).to be_empty
        end
      end
    end
  end

  describe "activation" do
    let!(:current) { create(:semantic_index, :ready, title: "Qwen3 baseline") }
    let!(:candidate) { create(:semantic_index, :ready, title: "Nomic small") }

    before { connection.feature_bindings.create!(feature_key: "semantic_search", semantic_index: current) }

    it "groups the active semantic index above the others" do
      get semantic_search_path

      rows = page.all("[data-test-selector^='llm-semantic-index--row-']")
      expect(rows.pluck("data-test-selector"))
        .to eq(["llm-semantic-index--row-#{current.id}", "llm-semantic-index--row-#{candidate.id}"])

      active_row = page.find("[data-test-selector='llm-semantic-index--row-#{current.id}']")
      expect(active_row).to have_test_selector("llm-semantic-index--active-label",
                                               text: I18n.t("admin.semantic_indexes.active"))
      expect(active_row).to have_text("Qwen3 baseline")
      expect(active_row).to have_no_test_selector("llm-semantic-index--activate-#{current.id}")

      candidate_row = page.find("[data-test-selector='llm-semantic-index--row-#{candidate.id}']")
      expect(candidate_row).to have_no_test_selector("llm-semantic-index--active-label")
      expect(candidate_row).to have_test_selector("llm-semantic-index--activate-#{candidate.id}")
    end

    it "names both semantic indexes in the confirmation dialog" do
      get activation_dialog_semantic_index_path(candidate), headers: turbo_headers

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("admin.semantic_indexes.activate.body_switch_html",
                                              current: current.title, title: candidate.title))
    end

    it "activates a ready semantic index" do
      post activate_semantic_index_path(candidate)

      expect(response).to redirect_to(semantic_search_path)
      expect(flash[:notice]).to eq(I18n.t("admin.semantic_indexes.activate.success", title: candidate.title))
      expect(SemanticIndex.semantic_search_binding.semantic_index).to eq(candidate)
    end

    it "deletes the active semantic index and switches off semantic search" do
      delete semantic_index_path(current)

      expect(response).to redirect_to(semantic_search_path)
      expect(flash[:notice]).to eq(I18n.t(:notice_successful_delete))
      expect(SemanticIndex.exists?(current.id)).to be(false)
      expect(SemanticIndex.active).to be_nil
      expect(connection.feature_bindings.find_by(feature_key: "semantic_search").semantic_index_id).to be_nil
    end
  end

  describe "GET status" do
    def poll(reference = nil)
      get status_semantic_indexes_path(reference:), headers: turbo_headers
    end

    def current_reference = LlmConnections::SemanticIndexes::BoxComponent.new.reference

    it "morphs the box of a semantic index that started indexing and keeps polling" do
      create(:semantic_index, :indexing)

      poll

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('action="replace"', "poll-for-changes",
                                       'data-poll-for-changes-continuous-value="true"',
                                       "data-poll-for-changes-reference-value=\"#{current_reference}\"")
      expect(response.body).to include('method="morph"')
    end

    it "updates only the status cells while the same semantic indexes are indexing" do
      semantic_index = create(:semantic_index, :indexing)
      create(:work_package_embedding, semantic_index:)
      create(:work_package_embedding, semantic_index:, embedding: nil, failed_at: Time.current)
      create_list(:work_package, 2)

      poll(current_reference)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('action="update"',
                                       "target=\"llm-connections-semantic-indexes-status-component-#{semantic_index.id}\"",
                                       I18n.t("admin.semantic_indexes.indexing.progress", percentage: 50))
      expect(response.body).not_to include('action="replace"')
    end

    it "morphs the box with a recorded error and drops the poller once nothing is indexing" do
      create(:semantic_index, error_message: "Some Error")

      poll("outdated")

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('action="replace"', 'method="morph"',
                                       I18n.t("admin.semantic_indexes.states.failed"),
                                       "Some Error")
      expect(response.body).not_to include("poll-for-changes")
    end
  end
end
