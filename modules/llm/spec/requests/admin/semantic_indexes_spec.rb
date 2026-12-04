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
               type: :rails_request, with_flag: { llm_connection: true, semantic_search: true },
               with_settings: { llm_features_enabled: true } do
  include_context "with an embedding model offered"

  shared_let(:admin) { create(:admin) }

  let(:turbo_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }
  let(:valid_params) do
    { semantic_index: { title: "Nomic small", description: "Trial", model_id: "bge-m3",
                        embedding_vector_dimensions: 768, context_token_length: 2048 } }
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

  describe "with the semantic search flag on but pgvector unavailable" do
    before { allow(OpenProject::Llm::Pgvector).to receive(:available?).and_return(false) }

    it "shows the box below the pgvector warning on the feature configuration" do
      create(:semantic_index, title: "Qwen3 baseline")

      get llm_feature_bindings_path

      expect(page).to have_test_selector("llm-feature-bindings--pgvector-unavailable")
      expect(page).to have_test_selector("llm-semantic-index--box", text: "Qwen3 baseline")
    end

    it "creates the semantic index" do
      post semantic_indexes_path, params: valid_params

      expect(response).to redirect_to(llm_feature_bindings_path)
      expect(SemanticIndex.sole).to have_attributes(title: "Nomic small")
      expect(SemanticIndex.sole.status).to eq("not_indexed")
    end

    it "refuses to start indexing" do
      semantic_index = create(:semantic_index, title: "Qwen3 baseline")

      post start_indexing_semantic_index_path(semantic_index)

      expect(response).to redirect_to(llm_feature_bindings_path)
      expect(flash[:error]).to eq(I18n.t("admin.semantic_indexes.indexing.not_ready.pgvector_missing"))
      expect(semantic_index.reload.status).to eq("not_indexed")
      expect(GoodJob::Job.where(job_class: Llm::IndexWorkPackagesJob.name)).to be_empty
    end
  end

  describe "as a non-admin" do
    before { login_as create(:user) }

    it "refuses to create an semantic index" do
      post semantic_indexes_path, params: valid_params

      expect(response).to have_http_status(:forbidden)
      expect(SemanticIndex.count).to eq(0)
    end

    it "refuses to start indexing" do
      semantic_index = create(:semantic_index, :indexing)

      post start_indexing_semantic_index_path(semantic_index)

      expect(response).to have_http_status(:forbidden)
      expect(semantic_index.reload.status).to eq("indexing")
    end

    it "refuses to stop indexing" do
      semantic_index = create(:semantic_index, :indexing)

      post stop_indexing_semantic_index_path(semantic_index)

      expect(response).to have_http_status(:forbidden)
      expect(semantic_index.reload.status).to eq("indexing")
    end

    it "refuses to toggle automatic indexing" do
      semantic_index = create(:semantic_index)

      post toggle_automatic_indexing_semantic_index_path(semantic_index)

      expect(response).to have_http_status(:forbidden)
      expect(semantic_index.reload.automatic_updates).to be(true)
    end
  end

  describe "GET /admin/llm_feature_bindings" do
    it "lists the semantic indexes below the features" do
      create(:semantic_index, title: "Qwen3 baseline")

      get llm_feature_bindings_path

      expect(response).to have_http_status(:ok)
      expect(page).to have_test_selector("llm-semantic-index--box", text: "Qwen3 baseline")
      expect(page).to have_test_selector("llm-semantic-index--box",
                                         text: I18n.t("admin.semantic_indexes.states.not_indexed"))
      expect(page).to have_test_selector("llm-semantic-index--new-button")
    end

    it "marks semantic indexes with automatic updates disabled in the automatic indexing column" do
      create(:semantic_index, title: "Qwen3 baseline", automatic_updates: false)

      get llm_feature_bindings_path

      expect(page).to have_test_selector("llm-semantic-index--box",
                                         text: I18n.t("admin.semantic_indexes.automatic_indexing.disabled"))
    end

    it "shows an empty state while no semantic index exists" do
      get llm_feature_bindings_path

      expect(page).to have_test_selector("llm-semantic-index--box",
                                         text: I18n.t("admin.semantic_indexes.box.empty_title"))
      expect(page).to have_test_selector("llm-semantic-index--box",
                                         text: I18n.t("admin.semantic_indexes.box.empty_description"))
    end

    it "hides the box without the semantic search flag", with_flag: { llm_connection: true, semantic_search: false } do
      get llm_feature_bindings_path

      expect(page).to have_no_test_selector("llm-semantic-index--box")
    end
  end

  describe "GET new_dialog" do
    it "offers only embedding models" do
      get new_dialog_semantic_indexes_path, headers: turbo_headers

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("admin.semantic_indexes.dialog.new_title"))

      items = Nokogiri::HTML(response.parsed_body).at_css("opce-autocompleter")["data-items"]
      expect(JSON.parse(items).pluck("id")).to contain_exactly("bge-m3")
    end
  end

  describe "POST /admin/semantic_indexes" do
    it "creates the semantic index and returns to the feature configuration" do
      post semantic_indexes_path, params: valid_params

      expect(response).to redirect_to(llm_feature_bindings_path)
      expect(SemanticIndex.sole).to have_attributes(title: "Nomic small", model_id: "bge-m3",
                                                    embedding_vector_dimensions: 768,
                                                    context_token_length: 2048)
      expect(SemanticIndex.sole.status).to eq("not_indexed")
    end

    it "re-renders the form with errors" do
      post semantic_indexes_path, params: { semantic_index: valid_params[:semantic_index].merge(model_id: "qwen3.6-27b") },
                                  headers: turbo_headers

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include(I18n.t("activerecord.errors.models.semantic_index.attributes.model_id.not_offered"))
      expect(SemanticIndex.count).to eq(0)
    end

    context "with automatic updates", with_good_job_batches: [Llm::IndexWorkPackagesJob] do
      def index_jobs
        GoodJob::Job.where(job_class: Llm::IndexWorkPackagesJob.name,
                           concurrency_key: Llm::IndexWorkPackagesJob.concurrency_key(SemanticIndex.sole.id))
      end

      it "creates the semantic index with automatic updates enabled by default and schedules an indexing job" do
        post semantic_indexes_path, params: valid_params

        expect(response).to redirect_to(llm_feature_bindings_path)
        expect(SemanticIndex.sole.automatic_updates).to be(true)
        expect(index_jobs.map { it.serialized_params["arguments"] }).to eq([[SemanticIndex.sole.id]])
      end

      it "creates the semantic index with automatic updates disabled and schedules no indexing job" do
        post semantic_indexes_path, params: { semantic_index: valid_params[:semantic_index].merge(automatic_updates: "0") }

        expect(response).to redirect_to(llm_feature_bindings_path)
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

    it "locks the parameters in the edit dialog" do
      get edit_dialog_semantic_index_path(semantic_index), headers: turbo_headers

      expect(response.body).to include(CGI.escapeHTML(I18n.t("admin.semantic_indexes.form.immutable")))
    end

    it "updates the semantic index" do
      patch semantic_index_path(semantic_index),
            params: { semantic_index: { title: "Qwen3 production", description: "Production index" } }

      expect(response).to redirect_to(llm_feature_bindings_path)
      expect(semantic_index.reload).to have_attributes(title: "Qwen3 production", description: "Production index")
    end

    it "refuses to change the parameters" do
      patch semantic_index_path(semantic_index),
            params: { semantic_index: { context_token_length: 4096 } },
            headers: turbo_headers

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include(CGI.escapeHTML(I18n.t("admin.semantic_indexes.form.immutable")))
      expect(semantic_index.reload.context_token_length).to eq(8192)
    end

    it "enables or disables automatic updates" do
      patch semantic_index_path(semantic_index),
            params: { semantic_index: { automatic_updates: "0" } }

      expect(response).to redirect_to(llm_feature_bindings_path)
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

      expect(response).to redirect_to(llm_feature_bindings_path)
      expect(SemanticIndex.count).to eq(0)
    end

    context "when indexing", with_good_job_batches: [Llm::IndexWorkPackagesJob] do
      def index_jobs = GoodJob::Job.where(job_class: Llm::IndexWorkPackagesJob.name)

      before { create(:work_package) }

      it "starts indexing" do
        post start_indexing_semantic_index_path(semantic_index)

        expect(response).to redirect_to(llm_feature_bindings_path)
        expect(flash[:notice]).to eq(I18n.t("admin.semantic_indexes.start_indexing.started", title: semantic_index.title))
        expect(semantic_index.reload.status).to eq("indexing")
        expect(index_jobs.count).to eq(1)
      end

      it "re-indexes a ready semantic index" do
        create(:work_package_embedding, semantic_index:)

        post start_indexing_semantic_index_path(semantic_index)

        expect(semantic_index.reload.status).to eq("indexing")
        expect(index_jobs.count).to eq(1)
      end

      context "with a running batch" do
        let!(:semantic_index) { create(:semantic_index, :indexing, title: "Qwen3 baseline") }

        it "refuses to start indexing twice" do
          post start_indexing_semantic_index_path(semantic_index)

          expect(flash[:error]).to eq(I18n.t("admin.semantic_indexes.start_indexing.not_indexable"))
          expect(index_jobs).to be_empty
        end

        it "shows a stop button while indexing" do
          get llm_feature_bindings_path

          expect(page).to have_test_selector("llm-semantic-index--stop-indexing-#{semantic_index.id}")
          expect(page).to have_no_test_selector("llm-semantic-index--start-indexing-#{semantic_index.id}")
        end

        it "stops indexing" do
          post stop_indexing_semantic_index_path(semantic_index)

          expect(response).to redirect_to(llm_feature_bindings_path)
          expect(flash[:notice])
            .to eq(I18n.t("admin.semantic_indexes.stop_indexing.stopped", title: semantic_index.title))
          expect(semantic_index.reload.status).to eq("not_indexed")
        end
      end

      it "refuses to stop when not indexing" do
        post stop_indexing_semantic_index_path(semantic_index)

        expect(response).to redirect_to(llm_feature_bindings_path)
        expect(flash[:error]).to eq(I18n.t("admin.semantic_indexes.stop_indexing.not_indexing"))
        expect(semantic_index.reload.status).to eq("not_indexed")
      end
    end
  end

  describe "automatic indexing toggle" do
    let!(:semantic_index) { create(:semantic_index, title: "Qwen3 baseline") }

    it "offers disabling automatic indexing in the action menu" do
      get llm_feature_bindings_path

      expect(page).to have_test_selector("llm-semantic-index--disable-automatic-indexing-#{semantic_index.id}",
                                         text: I18n.t("admin.semantic_indexes.menu.disable_automatic_indexing"))
    end

    context "when automatic indexing is disabled" do
      before { semantic_index.update!(automatic_updates: false) }

      it "offers enabling automatic indexing in the action menu" do
        get llm_feature_bindings_path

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

        expect(response).to redirect_to(llm_feature_bindings_path)
        expect(flash[:notice])
          .to eq(I18n.t("admin.semantic_indexes.toggle_automatic_indexing.disabled", title: semantic_index.title))
        expect(semantic_index.reload.automatic_updates).to be(false)
        expect(index_jobs).to be_empty
      end

      it "enables automatic indexing and schedules an indexing job for the index" do
        semantic_index.update!(automatic_updates: false)

        post toggle_automatic_indexing_semantic_index_path(semantic_index)

        expect(response).to redirect_to(llm_feature_bindings_path)
        expect(flash[:notice])
          .to eq(I18n.t("admin.semantic_indexes.toggle_automatic_indexing.enabled", title: semantic_index.title))
        expect(semantic_index.reload.automatic_updates).to be(true)
        expect(index_jobs.map { it.serialized_params["arguments"] }).to eq([[semantic_index.id]])
      end

      context "with an ongoing indexing run" do
        let!(:semantic_index) { create(:semantic_index, :indexing, title: "Qwen3 baseline") }

        it "disabling automatic indexing discards the ongoing indexing jobs" do
          post toggle_automatic_indexing_semantic_index_path(semantic_index)

          expect(response).to redirect_to(llm_feature_bindings_path)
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
      get llm_feature_bindings_path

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

      expect(response).to redirect_to(llm_feature_bindings_path)
      expect(flash[:notice]).to eq(I18n.t("admin.semantic_indexes.activate.success", title: candidate.title))
      expect(SemanticIndex.semantic_search_binding.semantic_index).to eq(candidate)
    end

    it "refuses to delete the active semantic index" do
      delete semantic_index_path(current)

      expect(flash[:error]).to include(I18n.t("activerecord.errors.models.semantic_index.attributes.base.active"))
      expect(SemanticIndex.exists?(current.id)).to be(true)
    end
  end

  describe "GET status" do
    it "reports the progress of a semantic index that is indexing and keeps polling" do
      semantic_index = create(:semantic_index, :indexing)
      create(:work_package_embedding, semantic_index:)
      create(:work_package_embedding, semantic_index:, embedding: nil, failed_at: Time.current)
      create_list(:work_package, 2)

      get status_semantic_indexes_path, headers: turbo_headers

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("turbo-stream",
                                       I18n.t("admin.semantic_indexes.indexing.progress", percentage: 50),
                                       "poll-for-changes")
      expect(response.body).to include('method="morph"', 'data-poll-for-changes-continuous-value="true"')
    end

    it "morphs the box with a recorded error and drops the poller once nothing is indexing" do
      create(:semantic_index, error_message: "Some Error")

      get status_semantic_indexes_path, headers: turbo_headers

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("turbo-stream",
                                       I18n.t("admin.semantic_indexes.states.failed"),
                                       "Some Error",
                                       'method="morph"')
      expect(response.body).not_to include("poll-for-changes")
    end
  end
end
