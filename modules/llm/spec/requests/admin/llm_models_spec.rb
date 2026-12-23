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

RSpec.describe "Admin LLM models", :llm_server_helpers, :skip_csrf, :webmock,
               type: :rails_request, with_flag: { llm_connection: true },
               with_settings: { llm_features_enabled: true } do
  let(:admin) { create(:admin) }
  let(:base_url) { "https://example.com/v1" }

  # The picker is an autocompleter, so its options are serialized into the
  # element rather than rendered as markup.
  def default_models_picker(field)
    Nokogiri::HTML(response.parsed_body.to_s)
            .css("[data-test-selector='llm-connection--defaults-form'] opce-autocompleter")
            .find { |node| node["data-input-name"].include?(field.to_s) }
  end

  def offered_default_models(field = :default_chat_model_id)
    ids = JSON.parse(default_models_picker(field)["data-items"]).pluck("id").compact_blank

    LlmModel.where(id: ids).pluck(:external_id)
  end

  def selected_in_default_models(field)
    JSON.parse(default_models_picker(field)["data-model"])&.fetch("id").presence
  end

  def refresh_defaults(**fields)
    post refresh_defaults_llm_models_path,
         params: { llm_connection: { default_chat_model_id: "", **fields } },
         headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  describe "with the feature flag off", with_flag: { llm_connection: false } do
    before { login_as admin }

    it "does not expose the endpoints" do
      get llm_models_path
      expect(response).to have_http_status(:not_found)

      post refresh_llm_models_path
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /admin/llm_models" do
    it "is not reachable for non-admins" do
      login_as create(:user)
      get llm_models_path

      expect(response).to have_http_status(:forbidden)
    end

    context "when logged in as admin" do
      before { login_as admin }

      it "shows the shared header description whether or not models were fetched" do
        create(:inference_provider, :with_models, base_url:)

        get llm_models_path

        expect(response.body).to include(I18n.t("admin.llm_connections.header_description"))
        expect(response.body).not_to include("Reported by the server on")
      end

      # The controller reads turboStreamRequest; with the old name the value was
      # ignored, live updates stayed off and typing sent no request at all.
      # Nothing caught it because the request spec calls /search directly.
      it "declares live updates on the filter form, so the input is listened to" do
        create(:inference_provider, :with_models, base_url:)

        get llm_models_path

        expect(page).to have_css("[data-controller~='filter--filters-form']" \
                                 "[data-filter--filters-form-turbo-stream-request-value='true']")
      end

      it "lists the cached models without contacting the server" do
        create(:inference_provider, :with_models, base_url:)

        get llm_models_path

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("qwen3.6-27b")
        expect(a_request(:get, "#{base_url}/models")).not_to have_been_made
      end

      # ".icon:before" carries the padding and color and "a.icon:hover" removes
      # the underline, and both select the anchor, so the classes cannot sit on
      # an inner <i> as op_icon would place them.
      it "puts the icon classes on the action anchor itself" do
        create(:inference_provider, :with_models, base_url:)
        llm_model = LlmModel.find_by(external_id: "qwen3.6-27b")

        get llm_models_path

        expect(page).to have_css("a.icon.icon-edit[href='#{edit_llm_model_path(llm_model)}']", visible: :all)
        expect(page).to have_css("a.icon.icon-edit .sr-only", text: I18n.t(:button_edit), visible: :all)
      end

      it "shows every model as either a chat or an embedding model" do
        provider = create(:inference_provider, base_url:)
        create(:llm_model, inference_provider: provider, external_id: "bge-m3")
        create(:llm_model, inference_provider: provider, external_id: "qwen3.6-27b")
        create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings",
                                        state: "supported", source: "probe")

        get llm_models_path

        expect(response.body).to include("Embedding")
        expect(response.body).to include("Chat")
        expect(response.body).not_to include("Unknown")
      end

      it "keeps a long model name readable through the truncation" do
        provider = create(:inference_provider, base_url:)
        long_name = "publisher/a-very-long-model-name-that-does-not-fit-the-column-32b-instruct-2026-05"
        create(:llm_model, inference_provider: provider, external_id: long_name)

        get llm_models_path

        expect(response.body).to include("Truncate-text--expandable")
        expect(response.body).to include("title=\"#{long_name}\"")
      end

      it "keeps the source label short and spells it out on hover" do
        provider = create(:inference_provider, base_url:)
        create(:llm_model, inference_provider: provider, external_id: "qwen3.6-27b")

        get llm_models_path

        cell = page.find(".op-border-box-grid__row-item.source")
        expect(cell[:class]).to include("-no-ellipsis")
        expect(cell.find(".Label").text).to eq("Server")
        expect(cell.find(".Label")[:title]).to eq("Reported by the server")
      end

      it "offers the default chat model next to the models it may be chosen from" do
        provider = create(:inference_provider, :with_models, base_url:)
        create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings",
                                        state: "supported", source: "probe")

        get llm_models_path

        expect(response.body).to include(I18n.t("admin.llm_models.defaults.heading"))

        refresh_defaults(default_chat_provider_id: provider.id)

        # An embedding model is a different kind of model, not a chat choice.
        expect(offered_default_models).to contain_exactly("qwen3.6-27b")
      end

      it "keeps offering a stored default the server has since withdrawn" do
        provider = create(:inference_provider, :with_models, base_url:)
        withdrawn_model = create(:llm_model, :withdrawn, inference_provider: provider, external_id: "retired-model")
        LlmConnection.current.update_columns(default_chat_model_id: withdrawn_model.id)

        get llm_models_path

        expect(offered_default_models).to contain_exactly("qwen3.6-27b", "bge-m3", "retired-model")
      end

      it "asks for no default while no model is stored" do
        create(:inference_provider, base_url:)

        get llm_models_path

        expect(response.body).to include(I18n.t("admin.llm_models.index.blank_title"))
        expect(page).to have_no_test_selector("llm-connection--defaults-form")
      end

      it "shows the default read-only when the environment owns the connection" do
        provider = create(:inference_provider, :with_models, base_url:)
        create(:llm_connection, :provisioned_from_env, default_chat_model: provider.models.find_by(external_id: "qwen3.6-27b"))
        allow(Setting).to receive(:llm_connection).and_return({ "base_url" => base_url })

        get llm_models_path

        expect(response.body).to include("configured via environment variables")
        expect(page).to have_css("[data-test-selector='llm-connection--defaults-form'] opce-autocompleter[data-disabled='true']")
        expect(page).to have_no_button("Save")
      end

      it "offers only models known to embed as the default embedding model",
         with_flag: { llm_connection: true, semantic_search: true } do
        provider = create(:inference_provider, :with_models, base_url:)
        create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings",
                                        state: "supported", source: "probe")

        refresh_defaults(default_embedding_provider_id: provider.id)

        expect(offered_default_models(:default_embedding_model_id)).to contain_exactly("bge-m3")
        expect(response.body).to include("huggingface.co/blog/getting-started-with-embeddings")
      end

      # An unconfirmed capability is not a capability: offering such a model
      # invites a choice that fails much later, at index time.
      it "says how to make a model eligible while none is known to embed",
         with_flag: { llm_connection: true, semantic_search: true } do
        create(:inference_provider, :with_models, base_url:)

        get llm_models_path

        expect(response.body).to include("set its type to Embedding model")
      end

      # Otherwise a save would silently blank a working configuration.
      it "keeps the stored embedding default listed, flagged, once it is ruled out",
         with_flag: { llm_connection: true, semantic_search: true } do
        provider = create(:inference_provider, :with_models, base_url:)
        LlmConnection.current.update_column(:default_embedding_model_id, provider.models.find_by(external_id: "qwen3.6-27b").id)

        get llm_models_path

        expect(offered_default_models(:default_embedding_model_id)).to include("qwen3.6-27b")
        expect(response.body).to include("not known to create embeddings")
      end

      it "sends the administrator to the settings while the features are off",
         with_settings: { llm_features_enabled: false } do
        create(:inference_provider, :with_models, base_url:)

        get llm_models_path

        expect(response).to redirect_to(llm_connection_path)
        expect(flash[:notice]).to eq(I18n.t("admin.llm_connections.disabled_notice"))
      end

      context "without a provider" do
        it "says that models need a provider and leads to adding one" do
          get llm_models_path

          expect(response).to have_http_status(:ok)
          expect(page).to have_css("[data-test-selector='llm-models--no-provider'] a[href='#{new_inference_provider_path}']")
          expect(response.body).to include(I18n.t("admin.llm_models.no_provider"))
          expect(response.body).to include("llm-settings--tabs")
        end

        it "shows the same page for the address of a provider that is gone" do
          get llm_models_path(inference_provider_id: 0)

          expect(response).to have_http_status(:ok)
          expect(page).to have_css("[data-test-selector='llm-models--no-provider']")
        end

        it "keeps the other pages of the models behind a provider" do
          get new_llm_model_path

          expect(response).to redirect_to(llm_connection_path)
        end
      end
    end
  end

  describe "POST /admin/llm_models/refresh" do
    let!(:provider) { create(:inference_provider, base_url:) }
    let(:connection) { LlmConnection.current }

    before { login_as admin }

    it "fetches the model list again" do
      mock_llm_models_response(base_url)

      post refresh_llm_models_path

      expect(response).to redirect_to(llm_models_path(inference_provider_id: provider.id))
      expect(provider.reload.available_model_ids).to contain_exactly("qwen3.6-27b", "bge-m3")
      expect(flash[:notice]).to eq(I18n.t("admin.llm_models.refresh.success"))
    end

    it "says so when the server cannot be reached" do
      mock_llm_models_response(base_url, timeout: true)

      post refresh_llm_models_path

      expect(response).to redirect_to(llm_models_path(inference_provider_id: provider.id))
      expect(flash[:error]).to be_present
    end
  end

  describe "the list of a provider" do
    let(:elsewhere) { "https://elsewhere.example/v1" }
    let(:list_of_other_provider) { llm_models_path(inference_provider_id: other_provider.id) }
    let!(:provider) { create(:inference_provider, :with_models, title: "A first", base_url:) }
    let!(:other_provider) { create(:inference_provider, title: "Elsewhere", base_url: elsewhere) }
    let!(:other_model) { create(:llm_model, inference_provider: other_provider, external_id: "llama4-8b") }

    before { login_as admin }

    it "opens on the first provider by title" do
      get llm_models_path

      expect(page).to have_text("qwen3.6-27b")
      expect(page).to have_no_text("llama4-8b")
    end

    it "is shown when selected" do
      get list_of_other_provider

      expect(page).to have_text("llama4-8b")
      expect(page).to have_no_text("qwen3.6-27b")
    end

    it "is answered with a 404 for a provider that does not exist" do
      get llm_models_path(inference_provider_id: 0)

      expect(response).to have_http_status(:not_found)
    end

    it "offers every provider in the select, by title, and no others" do
      get list_of_other_provider

      select = page.find("[data-test-selector='llm-models--provider-select']")
      expect(select.all("a").map { it.text.strip }).to eq(["A first", "Elsewhere"])
      expect(select).to have_link("Elsewhere", href: list_of_other_provider)
      expect(select).to have_link("A first", href: llm_models_path(inference_provider_id: provider.id))
    end

    it "takes the labels from the verdicts of its own provider" do
      create(:llm_model, inference_provider: provider, external_id: "shared")
      create(:llm_capability_verdict, inference_provider: provider, model_id: "shared", state: "supported")
      other_row = create(:llm_model, inference_provider: other_provider, external_id: "shared")

      get list_of_other_provider

      expect(page.find("[data-test-selector='llm-model--edit-#{other_row.id}']").ancestor("[role='row']"))
        .to have_css(".Label", exact_text: "Chat")
    end

    it "says when a provider has no list yet" do
      empty = create(:inference_provider, title: "Empty", base_url: "https://empty.example/v1")

      get llm_models_path(inference_provider_id: empty.id)

      expect(CGI.unescapeHTML(response.body)).to include(I18n.t("admin.llm_models.index.blank_description_unfetched"))
    end

    it "says something else when a server reported nothing" do
      empty = create(:inference_provider, title: "Empty", base_url: "https://empty.example/v1",
                                          last_synced_at: Time.current)

      get llm_models_path(inference_provider_id: empty.id)

      expect(CGI.unescapeHTML(response.body)).to include(I18n.t("admin.llm_models.index.blank_description"))
    end

    it "stays selected when filtering" do
      filters = [{ name: { operator: "~", values: ["llama"] } }].to_json

      get search_llm_models_path(inference_provider_id: other_provider.id, filters:),
          headers: { "Accept" => "text/vnd.turbo-stream.html" }

      expect(response.body).to include("llama4-8b", "inference_provider_id=#{other_provider.id}")
      expect(response.body).not_to include("qwen3.6-27b")
    end

    it "stays selected when paging", with_settings: { per_page_options: "1,20" } do
      create(:llm_model, inference_provider: other_provider, external_id: "llama5-8b")

      get llm_models_path(inference_provider_id: other_provider.id, per_page: 1)

      links = page.all("nav a").pluck(:href).grep(/page=2/)
      expect(links).to all(include("inference_provider_id=#{other_provider.id}"))
      expect(links).not_to be_empty
    end

    it "is refreshed on its own" do
      list_request = mock_llm_models_response(elsewhere, models: [{ id: "llama5-8b", object: "model", owned_by: "vllm" }])

      post refresh_llm_models_path(inference_provider_id: other_provider.id)

      expect(response).to redirect_to(list_of_other_provider)
      expect(list_request).to have_been_made.once
      expect(other_provider.models.active.pluck(:external_id)).to eq(["llama5-8b"])
      expect(provider.models.pluck(:external_id)).to contain_exactly("qwen3.6-27b", "bge-m3")
    end

    it "offers adding a model to it" do
      get new_llm_model_path(inference_provider_id: other_provider.id)

      expect(page).to have_css("form[action='#{list_of_other_provider}']")
    end

    it "takes a model added by hand" do
      post list_of_other_provider, params: { llm_model: { external_id: "hand-typed" } }

      expect(response).to redirect_to(list_of_other_provider)
      expect(other_provider.models.manual.pluck(:external_id)).to eq(["hand-typed"])
      expect(provider.models.manual).to be_empty
    end

    it "keeps a type chosen on a row with the provider of that row" do
      patch llm_model_path(other_model), params: { llm_model: { model_type: "embedding" } }

      expect(response).to redirect_to(list_of_other_provider)
      expect(other_provider.capability_verdicts.find_by!(model_id: "llama4-8b", capability: "embeddings"))
        .to be_supported
      expect(provider.capability_verdicts.for_model("llama4-8b")).to be_empty
    end

    it "returns to itself after a hand-added model is removed" do
      manual = create(:llm_model, :manual, inference_provider: other_provider)

      delete llm_model_path(manual)

      expect(response).to redirect_to(list_of_other_provider)
      expect(LlmModel.exists?(manual.id)).to be(false)
    end

    it "returns to itself after the default models are saved" do
      get list_of_other_provider

      expect(page).to have_css("form[action='#{defaults_llm_models_path(inference_provider_id: other_provider.id)}']")

      patch defaults_llm_models_path(inference_provider_id: other_provider.id),
            params: { llm_connection: { default_chat_model_id: other_model.id } }

      expect(response).to redirect_to(list_of_other_provider)
    end
  end

  describe "paginating the model list" do
    let!(:provider) { create(:inference_provider, base_url: "https://example.com/v1") }
    let(:connection) { LlmConnection.current }

    before do
      login_as admin
      # A gateway can report hundreds; OpenRouter returns 341.
      25.times { |n| create(:llm_model, inference_provider: provider, external_id: format("model-%03d", n)) }
    end

    def rendered_rows(body) = body.scan("llm-model--edit-").size

    it "shows one page of rows at a time rather than every model" do
      get llm_models_path, params: { per_page: 20 }

      expect(rendered_rows(response.body)).to eq(20)
      expect(response.body).to include("op-pagination")
    end

    it "serves the remainder on the next page" do
      get llm_models_path, params: { per_page: 20, page: 2 }

      expect(rendered_rows(response.body)).to eq(5)
    end
  end

  describe "filtering the model list" do
    let!(:provider) { create(:inference_provider, base_url: "https://example.com/v1") }
    let(:connection) { LlmConnection.current }
    let(:filters) { [{ name: { operator: "~", values: ["bge"] } }].to_json }

    before do
      login_as admin
      create(:llm_model, inference_provider: provider, external_id: "qwen3.6-27b")
      create(:llm_model, inference_provider: provider, external_id: "bge-m3")
      create(:llm_model, inference_provider: provider, external_id: "e5-large", display_name: "BGE compatible")
    end

    def rendered_rows(body) = body.scan("llm-model--edit-").size

    it "narrows the table to matching models" do
      get search_llm_models_path, params: { filters: }

      expect(response).to have_http_status(:ok)
      # The identifier and the friendly name both match, since either is what
      # somebody would type.
      expect(rendered_rows(response.body)).to eq(2)
      expect(response.body).to include("bge-m3")
    end

    it "answers with a turbo stream so only the table is replaced" do
      get search_llm_models_path, params: { filters: }

      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
    end

    it "applies the filter to the full page too, so a shared link works" do
      get llm_models_path, params: { filters: }

      expect(rendered_rows(response.body)).to eq(2)
    end

    it "shows everything without a filter" do
      get llm_models_path

      expect(rendered_rows(response.body)).to eq(3)
    end
  end

  # Manual entry exists for servers that route /v1/chat/completions but expose no
  # model list -- OpenProject's own hosted gateway does exactly that today.
  describe "models entered by hand" do
    let!(:provider) { create(:inference_provider, base_url:) }
    let(:connection) { LlmConnection.current }

    before { login_as admin }

    describe "POST /admin/llm_models" do
      it "accepts everything the edit screen accepts" do
        post llm_models_path, params: { llm_model: { external_id: "bge-m3",
                                                     display_name: "BGE M3",
                                                     admin_context_window: "8192",
                                                     model_type: "embedding" } }

        llm_model = provider.models.find_by(external_id: "bge-m3")
        expect(llm_model.display_name).to eq("BGE M3")
        expect(llm_model.context_window).to eq(8192)

        verdicts = provider.capability_verdicts.for_model("bge-m3").pluck(:capability, :state, :source)
        expect(verdicts).to include(["embeddings", "supported", "admin"])
      end

      it "adds a model an administrator names" do
        post llm_models_path, params: { llm_model: { external_id: "qwen3.6-35b-a3b" } }

        expect(response).to redirect_to(llm_models_path(inference_provider_id: provider.id))
        llm_model = provider.models.find_by(external_id: "qwen3.6-35b-a3b")
        expect(llm_model).to be_manual
        expect(provider.available_model_ids).to include("qwen3.6-35b-a3b")
      end

      it "pins no type when the form is submitted untouched" do
        get new_llm_model_path
        form = response.parsed_body.at_css("[data-test-selector='llm-model--add-form']")
        fields = form.css("input[name^='llm_model['], select[name^='llm_model[']").to_h do |field|
          value = field.name == "select" ? (field.at_css("option[selected]") || field.at_css("option"))["value"] : field["value"]
          [field["name"][/\[(.+)\]/, 1], value.to_s]
        end

        post llm_models_path, params: { llm_model: fields.merge("external_id" => "text-embedding-3-small") }

        expect(response).to redirect_to(llm_models_path(inference_provider_id: provider.id))
        expect(fields).to include("model_type" => "")
        expect(provider.capability_verdicts.for_model("text-embedding-3-small")).to be_empty
      end

      it "rejects a duplicate" do
        create(:llm_model, inference_provider: provider, external_id: "already-there")

        post llm_models_path, params: { llm_model: { external_id: "already-there" } }

        expect(provider.models.where(external_id: "already-there").count).to eq(1)
      end

      it "makes the model bindable straight away" do
        post llm_models_path, params: { llm_model: { external_id: "qwen3.6-35b-a3b" } }

        patch text_assistant_path,
              params: { llm_feature_binding: { llm_model_id: provider.models.find_by!(external_id: "qwen3.6-35b-a3b").id } }

        expect(connection.feature_bindings.find_by(feature_key: "description_assistant").llm_model&.external_id)
          .to eq("qwen3.6-35b-a3b")
      end
    end

    describe "a refresh that cannot see the manual model" do
      it "keeps it, and withdraws discovered models instead" do
        create(:llm_model, inference_provider: provider, external_id: "was-discovered")
        post llm_models_path, params: { llm_model: { external_id: "hand-typed" } }
        mock_llm_models_response(base_url)

        post refresh_llm_models_path

        expect(provider.models.find_by(external_id: "hand-typed")).to be_active
        expect(provider.models.find_by(external_id: "was-discovered")).not_to be_active
        expect(provider.available_model_ids).to include("hand-typed", "qwen3.6-27b")
      end

      # The server reports an id and nothing else, so a refresh that adopts the
      # card verbatim would throw away the name an administrator gave the model.
      it "keeps an edited display name across a refresh that reports the model" do
        llm_model = create(:llm_model, :manual, inference_provider: provider, external_id: "qwen3.6-27b")
        patch llm_model_path(llm_model), params: { llm_model: { display_name: "Our house model" } }
        mock_llm_models_response(base_url)

        post refresh_llm_models_path

        expect(llm_model.reload.display_name).to eq("Our house model")
      end
    end

    describe "PATCH /admin/llm_models/:id" do
      let!(:llm_model) { create(:llm_model, :manual, inference_provider: provider, external_id: "hand-typed") }

      it "stores capabilities an administrator asserts" do
        patch llm_model_path(llm_model),
              params: { llm_model: { display_name: "Hand typed",
                                     model_type: "chat",
                                     capability_vision: "unsupported" } }

        expect(response).to redirect_to(llm_models_path(inference_provider_id: provider.id))
        expect(llm_model.reload.display_name).to eq("Hand typed")

        verdicts = provider.capability_verdicts.for_model("hand-typed").pluck(:capability, :state, :source)
        expect(verdicts).to include(["vision", "unsupported", "admin"])
      end

      it "stores a context window an administrator supplies" do
        patch llm_model_path(llm_model), params: { llm_model: { admin_context_window: "32768" } }

        expect(llm_model.reload.context_window).to eq(32_768)
        expect(llm_model.context_window_source).to eq(:admin)
      end

      # The administrator's figure wins over whatever the server or a registry said.
      it "prefers the administrator's context window over a reported one" do
        llm_model.update!(raw_metadata: { "max_model_len" => 8192 })

        patch llm_model_path(llm_model), params: { llm_model: { admin_context_window: "32768" } }

        expect(llm_model.reload.context_window).to eq(32_768)
      end

      it "falls back to the reported figure when cleared" do
        llm_model.update!(raw_metadata: { "max_model_len" => 8192, "admin_context_window" => 32_768 })

        patch llm_model_path(llm_model), params: { llm_model: { admin_context_window: "" } }

        expect(llm_model.reload.context_window).to eq(8192)
        expect(llm_model.context_window_source).to eq(:server)
      end

      it "makes an asserted type satisfy a feature that requires it",
         with_flag: { llm_connection: true, semantic_search: true } do
        patch llm_model_path(llm_model), params: { llm_model: { model_type: "embedding" } }

        options = LlmConnections::SelectableModelsQuery.new(provider, OpenProject::Llm::Features[:semantic_search]).call

        expect(options.map { it.model.external_id }).to include("hand-typed")
      end

      # Clearing an assertion records nothing rather than recording ignorance as
      # fact, so detection can still fill it in later.
      it "clears an assertion when set back to unspecified" do
        patch llm_model_path(llm_model), params: { llm_model: { capability_vision: "supported" } }
        patch llm_model_path(llm_model), params: { llm_model: { capability_vision: "" } }

        expect(provider.capability_verdicts.for_model("hand-typed").for_capability(:vision)).to be_empty
      end

      it "answers 404 for an unknown model before it reads the submitted fields" do
        patch llm_model_path(id: 0)

        expect(response).to have_http_status(:not_found)
      end

      it "answers 400 when the submitted fields are missing" do
        patch llm_model_path(llm_model)

        expect(response).to have_http_status(:bad_request)
      end

      it "refuses to clear the identifier and keeps the model as it was" do
        patch llm_model_path(llm_model), params: { llm_model: { external_id: "" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(llm_model.reload.external_id).to eq("hand-typed")
      end

      # An administrator looked at this deployment; a published registry did not.
      it "is not overwritten by registry enrichment" do
        patch llm_model_path(llm_model), params: { llm_model: { model_type: "embedding" } }

        LlmConnections::EnrichCapabilitiesService.new(provider).call

        verdict = provider.capability_verdicts.find_by(model_id: "hand-typed", capability: "embeddings")
        expect(verdict.source).to eq("admin")
        expect(verdict.state).to eq("supported")
      end
    end

    describe "choosing the model type" do
      let!(:llm_model) { create(:llm_model, :manual, inference_provider: provider, external_id: "hand-typed") }

      it "offers the chat capabilities to a chat model" do
        get edit_llm_model_path(llm_model)

        expect(page).to have_css("[data-test-selector='llm-model--chat-capabilities']", visible: :visible)
      end

      # An embedding model answers no chat request, so tool calling and the rest
      # cannot apply to it.
      it "hides the chat capabilities from an embedding model" do
        patch llm_model_path(llm_model), params: { llm_model: { model_type: "embedding" } }

        get edit_llm_model_path(llm_model)

        expect(page).to have_css("[data-test-selector='llm-model--chat-capabilities']", visible: :hidden)
        expect(page).to have_no_css("[data-test-selector='llm-model--chat-capabilities']", visible: :visible)
      end

      it "drops chat assertions when a model becomes an embedding model" do
        patch llm_model_path(llm_model), params: { llm_model: { model_type: "chat", capability_vision: "supported" } }

        patch llm_model_path(llm_model), params: { llm_model: { model_type: "embedding" } }

        verdicts = provider.capability_verdicts.for_model("hand-typed").pluck(:capability, :state)
        expect(verdicts).to contain_exactly(%w[embeddings supported])
      end

      # Saving a discovered model without touching its type must not turn what a
      # probe or a registry found into the administrator's own assertion.
      it "leaves the stored verdict alone when the type was not changed" do
        discovered = create(:llm_model, inference_provider: provider, external_id: "from-server")
        create(:llm_capability_verdict, inference_provider: provider, model_id: "from-server", capability: "embeddings",
                                        state: "unsupported", source: "probe")

        patch llm_model_path(discovered), params: { llm_model: { model_type: "chat", display_name: "From server" } }

        verdict = provider.capability_verdicts.find_by(model_id: "from-server", capability: "embeddings")
        expect(verdict.source).to eq("probe")
      end

      it "asserts whether an embedding model accepts custom dimensions" do
        patch llm_model_path(llm_model),
              params: { llm_model: { model_type: "embedding", capability_custom_dimensions: "unsupported" } }

        verdicts = provider.capability_verdicts.for_model("hand-typed").pluck(:capability, :state, :source)
        expect(verdicts).to contain_exactly(%w[embeddings supported admin], %w[custom_dimensions unsupported admin])
        expect(llm_model.reload.custom_dimensions_state).to eq("unsupported")
      end

      it "drops the custom dimensions assertion when a model becomes a chat model" do
        patch llm_model_path(llm_model),
              params: { llm_model: { model_type: "embedding", capability_custom_dimensions: "unsupported" } }

        patch llm_model_path(llm_model),
              params: { llm_model: { model_type: "chat", capability_custom_dimensions: "unsupported" } }

        verdicts = provider.capability_verdicts.for_model("hand-typed").pluck(:capability, :state)
        expect(verdicts).to contain_exactly(%w[embeddings unsupported])
      end

      it "offers what a probe found about custom dimensions without adopting it" do
        create(:llm_capability_verdict, inference_provider: provider, model_id: "hand-typed", capability: "embeddings",
                                        state: "supported", source: "admin")
        create(:llm_capability_verdict, inference_provider: provider, model_id: "hand-typed",
                                        capability: "custom_dimensions", state: "unsupported", source: "probe")

        get edit_llm_model_path(llm_model)

        select = page.find("[data-test-selector='llm-model--capability-custom_dimensions']", visible: :all)
        expect(select).to have_css("option[selected][value='']",
                                   text: "Inherit from server (not supported)", visible: :all)
      end

      it "re-renders the form when an asserted state is not a state" do
        patch llm_model_path(llm_model), params: { llm_model: { model_type: "chat", capability_vision: "maybe" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(provider.capability_verdicts.for_model("hand-typed")).to be_empty
      end
    end

    describe "the model type shown in the list" do
      it "reads as an embedding model once the type says so" do
        llm_model = create(:llm_model, :manual, inference_provider: provider, external_id: "bge-m3")
        patch llm_model_path(llm_model), params: { llm_model: { model_type: "embedding" } }

        get llm_models_path

        expect(response.body).to include("Embedding")
      end

      it "reads as a chat model when the type says so" do
        llm_model = create(:llm_model, :manual, inference_provider: provider, external_id: "qwen")
        patch llm_model_path(llm_model), params: { llm_model: { model_type: "chat" } }

        get llm_models_path

        expect(response.body).to include("Chat")
      end
    end

    describe "GET /admin/llm_models/new" do
      it "renders the add-model form" do
        get new_llm_model_path

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Model name")
      end

      # Not every administrator knows what an embedding model is.
      it "points at the documentation about model types" do
        get new_llm_model_path

        expect(page).to have_link("Read more", href: %r{huggingface\.co/blog/getting-started-with-embeddings})
      end

      it "re-renders with the error inline when the name is taken" do
        create(:llm_model, inference_provider: provider, external_id: "already-there")

        post llm_models_path, params: { llm_model: { external_id: "already-there" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(provider.models.where(external_id: "already-there").count).to eq(1)
      end
    end

    describe "renaming to a taken id" do
      it "re-renders the form with the error instead of failing" do
        create(:llm_model, inference_provider: provider, external_id: "taken")
        llm_model = create(:llm_model, :manual, inference_provider: provider, external_id: "mine")

        patch llm_model_path(llm_model), params: { llm_model: { external_id: "taken" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(llm_model.reload.external_id).to eq("mine")
      end
    end

    describe "DELETE /admin/llm_models/:id" do
      it "removes a manual model" do
        llm_model = create(:llm_model, :manual, inference_provider: provider, external_id: "hand-typed")

        delete llm_model_path(llm_model)

        expect(response).to redirect_to(llm_models_path(inference_provider_id: provider.id))
        expect(LlmModel.where(id: llm_model.id)).to be_empty
      end

      it "refuses while a connection default uses it" do
        llm_model = create(:llm_model, :manual, inference_provider: provider, external_id: "hand-typed")
        connection.update!(default_chat_model: llm_model)

        delete llm_model_path(llm_model)

        expect(response).to redirect_to(llm_models_path(inference_provider_id: provider.id))
        expect(flash[:error]).to include("Default chat model")
        expect(LlmModel.where(id: llm_model.id)).to exist
        expect(connection.reload.default_chat_model).to eq(llm_model)
      end

      it "refuses while a feature binding uses it" do
        llm_model = create(:llm_model, :manual, inference_provider: provider, external_id: "hand-typed")
        create(:llm_feature_binding, llm_connection: connection, llm_model:)

        delete llm_model_path(llm_model)

        expect(flash[:error]).to include("Text assistant")
        expect(LlmModel.where(id: llm_model.id)).to exist
      end

      it "refuses while a semantic index uses it" do
        llm_model = create(:llm_model, :manual, inference_provider: provider, external_id: "hand-typed")
        create(:semantic_index, title: "Docs", llm_model:)

        delete llm_model_path(llm_model)

        expect(flash[:error]).to include("Docs")
        expect(LlmModel.where(id: llm_model.id)).to exist
      end

      # Discovered models are the server's to add and remove, not the administrator's.
      it "refuses to remove a discovered model" do
        llm_model = create(:llm_model, inference_provider: provider, external_id: "from-server")

        delete llm_model_path(llm_model)

        expect(response).to have_http_status(:not_found)
        expect(LlmModel.where(id: llm_model.id)).to exist
      end
    end

    describe "the capability assertions a save touches" do
      let!(:llm_model) do
        create(:llm_model, :manual, inference_provider: provider, external_id: "hand-typed")
      end

      # An admin-sourced verdict is the one thing detection must never undo, and
      # a PATCH carrying one field used to clear all four: absent read the same
      # as blank, and blank means "withdraw the assertion".
      it "leaves an assertion alone when its field was not submitted" do
        patch llm_model_path(llm_model), params: { llm_model: { capability_vision: "supported" } }

        patch llm_model_path(llm_model), params: { llm_model: { display_name: "Renamed" } }

        expect(llm_model.reload.display_name).to eq("Renamed")
        expect(llm_model.verdict_for(:vision)&.state).to eq("supported")
      end

      it "withdraws an assertion whose field is submitted blank" do
        patch llm_model_path(llm_model), params: { llm_model: { capability_vision: "supported" } }

        patch llm_model_path(llm_model), params: { llm_model: { capability_vision: "" } }

        expect(llm_model.reload.verdict_for(:vision)).to be_nil
      end

      # Admin verdicts are sticky, so an untouched dropdown that asserted
      # "not an embedding model" could only be undone by editing the model again.
      it "asserts no type for a model created without one" do
        post llm_models_path, params: { llm_model: { external_id: "text-embedding-3-small" } }

        created = provider.models.find_by(external_id: "text-embedding-3-small")
        expect(created.verdict_for(:embeddings)).to be_nil
      end

      it "asserts the type a create actually chose" do
        post llm_models_path,
             params: { llm_model: { external_id: "text-embedding-3-small", model_type: "embedding" } }

        created = provider.models.find_by(external_id: "text-embedding-3-small")
        expect(created.verdict_for(:embeddings).state).to eq("supported")
        expect(created.verdict_for(:embeddings).source).to eq("admin")
      end
    end

    describe "an administrator's context window" do
      let!(:llm_model) do
        create(:llm_model, :manual, inference_provider: provider, external_id: "hand-typed")
      end

      it "refuses one that is not a positive number" do
        patch llm_model_path(llm_model), params: { llm_model: { admin_context_window: "abc" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(llm_model.reload.admin_context_window).to be_nil
      end

      it "keeps the rejected value in the field so the typo can be corrected" do
        patch llm_model_path(llm_model), params: { llm_model: { admin_context_window: "12k" } }

        expect(page).to have_field("llm_model[admin_context_window]", with: "12k", type: "text")
      end

      it "refuses a negative one" do
        patch llm_model_path(llm_model), params: { llm_model: { admin_context_window: "-5" } }

        expect(llm_model.reload.admin_context_window).to be_nil
      end
    end

    describe "an administrator's dimensions" do
      let!(:llm_model) { create(:llm_model, inference_provider: provider, external_id: "from-server") }

      it "are stored on a discovered model and shown in the list" do
        patch llm_model_path(llm_model), params: { llm_model: { embedding_vector_dimensions: "1024" } }

        expect(llm_model.reload.embedding_vector_dimensions).to eq(1024)

        get llm_models_path

        expect(page).to have_text("1,024")
      end

      it "fall back to what a probe measured once cleared" do
        create(:llm_capability_verdict, inference_provider: provider, model_id: "from-server", capability: "embeddings",
                                        state: "supported", source: "probe", detail: { "dimensions" => 768 })
        llm_model.update!(embedding_vector_dimensions: 1024)

        patch llm_model_path(llm_model), params: { llm_model: { embedding_vector_dimensions: "" } }

        expect(llm_model.reload.dimensions).to eq(768)
      end

      it "refuse what is not a positive number" do
        patch llm_model_path(llm_model), params: { llm_model: { embedding_vector_dimensions: "abc" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(llm_model.reload.embedding_vector_dimensions).to be_nil
      end

      it "say on the form what a probe measured" do
        create(:llm_capability_verdict, inference_provider: provider, model_id: "from-server", capability: "embeddings",
                                        state: "supported", source: "probe", detail: { "dimensions" => 768 })

        get edit_llm_model_path(llm_model)

        expect(page).to have_text(I18n.t("admin.llm_models.form.dimensions_known", value: 768))
      end
    end

    describe "GET /admin/llm_models/:id/delete_dialog" do
      let!(:llm_model) do
        create(:llm_model, :manual, inference_provider: provider, external_id: "hand-typed")
      end

      # Requested by the async-dialog Stimulus controller, which asks for a turbo
      # stream rather than HTML.
      it "names a connection default that keeps the model from being deleted" do
        connection.update!(default_chat_model: llm_model)

        get delete_dialog_llm_model_path(llm_model), headers: { "Accept" => "text/vnd.turbo-stream.html" }

        expect(response).to have_http_status(:ok)
        expect(response.body)
          .to include("Model in use", "hand-typed cannot be removed while it is in use: Default chat model.")
        expect(response.body).not_to include(%(action="#{llm_model_path(llm_model)}"))
      end

      it "offers the deletion when nothing depends on the model" do
        get delete_dialog_llm_model_path(llm_model), headers: { "Accept" => "text/vnd.turbo-stream.html" }

        expect(response.body).to include("no longer be offered to AI features")
        expect(response.body).to include(%(action="#{llm_model_path(llm_model)}"))
      end

      it "labels the confirm button Remove model rather than Delete" do
        get delete_dialog_llm_model_path(llm_model), headers: { "Accept" => "text/vnd.turbo-stream.html" }

        expect(response.body).to include('<span class="Button-label">Remove model</span>')
        expect(response.body).not_to include('<span class="Button-label">Delete</span>')
      end

      it "names a feature that keeps the model from being deleted" do
        create(:llm_feature_binding, llm_connection: connection, feature_key: "description_assistant",
                                     model_identifier: "hand-typed")

        get delete_dialog_llm_model_path(llm_model), headers: { "Accept" => "text/vnd.turbo-stream.html" }

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Text assistant")
      end

      it "names a semantic index that keeps the model from being deleted" do
        create(:semantic_index, title: "Docs", llm_model:)

        get delete_dialog_llm_model_path(llm_model), headers: { "Accept" => "text/vnd.turbo-stream.html" }

        expect(response).to have_http_status(:ok)
        expect(CGI.unescapeHTML(response.body))
          .to include("Model in use", "hand-typed cannot be removed while it is in use: Semantic index \"Docs\".")
        expect(response.body).not_to include(%(action="#{llm_model_path(llm_model)}"))
      end
    end

    describe "renaming a manually added model" do
      let!(:llm_model) do
        create(:llm_model, :manual, inference_provider: provider, external_id: "qwen/qwen3.6-35b-a3b")
      end

      before do
        connection.update!(default_chat_model: llm_model)
        create(:llm_feature_binding, llm_connection: connection, feature_key: "description_assistant",
                                     model_identifier: "qwen/qwen3.6-35b-a3b")
        create(:llm_capability_verdict, inference_provider: provider, model_id: "qwen/qwen3.6-35b-a3b", capability: "embeddings",
                                        state: "unsupported", source: "probe")
      end

      it "offers the identifier field on the edit page" do
        get edit_llm_model_path(llm_model)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("llm_model[external_id]")
      end

      it "does not offer it for a discovered model" do
        discovered = create(:llm_model, inference_provider: provider, external_id: "server-named")

        get edit_llm_model_path(discovered)

        expect(response).to have_http_status(:ok)
        expect(response.body).not_to include("llm_model[external_id]")
      end

      # A typo in a hand-typed identifier was previously only fixable by deleting
      # the model, which threw away everything asserted about it.
      it "renames it and carries every reference along" do
        patch llm_model_path(llm_model), params: { llm_model: { external_id: "qwen/qwen3.6-35b-a3b:bf16" } }

        expect(llm_model.reload.external_id).to eq("qwen/qwen3.6-35b-a3b:bf16")
        expect(connection.reload.default_chat_model).to eq(llm_model)
        expect(connection.feature_bindings.first.llm_model&.external_id).to eq("qwen/qwen3.6-35b-a3b:bf16")
        expect(provider.capability_verdicts.first.model_id).to eq("qwen/qwen3.6-35b-a3b:bf16")
      end

      it "keeps the feature resolving afterwards", with_flag: { llm_connection: true } do
        patch llm_model_path(llm_model), params: { llm_model: { external_id: "qwen/qwen3.6-35b-a3b:bf16" } }

        expect(Llm::Runtime.for(:description_assistant).model_id).to eq("qwen/qwen3.6-35b-a3b:bf16")
      end

      # The server names its own models; renaming one here would only be undone by
      # the next refresh.
      it "refuses to rename a discovered model" do
        discovered = create(:llm_model, inference_provider: provider, external_id: "server-named")

        patch llm_model_path(discovered), params: { llm_model: { external_id: "renamed" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(discovered.reload.external_id).to eq("server-named")
      end
    end

    # The seed creates the models the environment names as manual rows, and the
    # connection's defaults point at them.
    describe "a model the environment names as a default" do
      let!(:env_default) { create(:llm_model, :manual, inference_provider: provider, external_id: "env-chat") }
      let!(:hand_typed) { create(:llm_model, :manual, inference_provider: provider, external_id: "hand-typed") }
      let(:refusal) { I18n.t("admin.llm_models.configured_from_env") }

      before do
        connection.update_columns(default_chat_model_id: env_default.id, env_provisioned_at: Time.current)
        allow(Setting).to receive(:llm_connection)
                            .and_return({ "base_url" => base_url, "default_chat_model" => "env-chat" })
      end

      it "offers no delete action for it, unlike other models entered by hand" do
        get llm_models_path

        expect(page).to have_css("[data-test-selector='llm-model--edit-#{env_default.id}']", visible: :all)
        expect(page).to have_no_css("[data-test-selector='llm-model--delete-#{env_default.id}']", visible: :all)
        expect(page).to have_css("[data-test-selector='llm-model--delete-#{hand_typed.id}']", visible: :all)
      end

      it "refuses to open the delete dialog" do
        get delete_dialog_llm_model_path(env_default), headers: { "Accept" => "text/vnd.turbo-stream.html" }

        expect(response).to redirect_to(llm_models_path(inference_provider_id: provider.id))
        expect(flash[:error]).to eq(refusal)
      end

      it "refuses to delete it and keeps the default" do
        delete llm_model_path(env_default)

        expect(response).to redirect_to(llm_models_path(inference_provider_id: provider.id))
        expect(flash[:error]).to eq(refusal)
        expect(LlmModel.where(id: env_default.id)).to exist
        expect(connection.reload.default_chat_model_id).to eq(env_default.id)
      end

      it "does not offer to rename it" do
        get edit_llm_model_path(env_default)

        expect(response).to have_http_status(:ok)
        expect(response.body).not_to include("llm_model[external_id]")
      end

      it "refuses to rename it" do
        patch llm_model_path(env_default), params: { llm_model: { external_id: "renamed" } }

        expect(response).to redirect_to(llm_models_path(inference_provider_id: provider.id))
        expect(flash[:error]).to eq(refusal)
        expect(env_default.reload.external_id).to eq("env-chat")
      end

      it "refuses a rename whose identifier is not sent as a string" do
        patch llm_model_path(env_default), params: { llm_model: { external_id: false } }, as: :json

        expect(flash[:error]).to eq(refusal)
        expect(env_default.reload.external_id).to eq("env-chat")
      end

      it "refuses a rename whose identifier only reads like the current one" do
        env_default.update_columns(external_id: "true")

        patch llm_model_path(env_default), params: { llm_model: { external_id: true } }, as: :json

        expect(flash[:error]).to eq(refusal)
        expect(env_default.reload.external_id).to eq("true")
      end

      context "when a seed applies the environment's values after the request loaded the connection" do
        before do
          connection.update_columns(env_provisioned_at: nil)
          allow(OpenProject::Mutex).to receive(:with_advisory_lock_transaction).and_wrap_original do |original, *args, &block|
            LlmConnection.where(id: connection.id).update_all(env_provisioned_at: Time.current)
            original.call(*args, &block)
          end
        end

        it "refuses to delete it" do
          delete llm_model_path(env_default)

          expect(flash[:error]).to eq(refusal)
          expect(connection.reload.default_chat_model_id).to eq(env_default.id)
        end

        it "refuses to rename it" do
          patch llm_model_path(env_default), params: { llm_model: { external_id: "renamed" } }

          expect(flash[:error]).to eq(refusal)
          expect(env_default.reload.external_id).to eq("env-chat")
        end
      end

      context "when the environment no longer configures the connection" do
        before { allow(Setting).to receive(:llm_connection).and_return({}) }

        it "refuses to delete the former default while it is in use" do
          delete llm_model_path(env_default)

          expect(flash[:error]).to include("Default chat model")
          expect(LlmModel.where(id: env_default.id)).to exist
        end

        it "ends the environment's hold on the connection when the former default is renamed" do
          patch llm_model_path(env_default), params: { llm_model: { external_id: "renamed" } }

          expect(env_default.reload.external_id).to eq("renamed")
          expect(connection.reload.env_provisioned_at).to be_nil
        end
      end

      it "still takes a context window and capability assertions" do
        patch llm_model_path(env_default),
              params: { llm_model: { admin_context_window: "32768", capability_vision: "unsupported" } }

        expect(response).to redirect_to(llm_models_path(inference_provider_id: provider.id))
        expect(env_default.reload.context_window).to eq(32_768)
        expect(provider.capability_verdicts.for_model("env-chat").pluck(:capability, :state))
          .to include(%w[vision unsupported])
      end

      it "still deletes another model entered by hand" do
        delete llm_model_path(hand_typed)

        expect(response).to redirect_to(llm_models_path(inference_provider_id: provider.id))
        expect(LlmModel.where(id: hand_typed.id)).to be_empty
      end

      context "when the environment has not applied its values yet" do
        before { connection.update_columns(env_provisioned_at: nil) }

        it "refuses to delete it like any other default" do
          delete llm_model_path(env_default)

          expect(flash[:error]).to include("Default chat model")
          expect(LlmModel.where(id: env_default.id)).to exist
          expect(connection.reload.default_chat_model_id).to eq(env_default.id)
        end
      end
    end

    # Two administrators saving the same free identifier both pass the
    # uniqueness validation, so the second save only fails at the index.
    describe "an identifier taken after the uniqueness validation passed" do
      let(:taken) { I18n.t("activerecord.errors.messages.taken") }

      before do
        create(:llm_model, :manual, inference_provider: provider, external_id: "taken-meanwhile")
        uniqueness = LlmModel.validators_on(:external_id).grep(ActiveRecord::Validations::UniquenessValidator).first
        allow(uniqueness).to receive(:validate_each)
      end

      it "re-renders the new model form with the error" do
        post llm_models_path, params: { llm_model: { external_id: "taken-meanwhile" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include(taken)
        expect(provider.models.where(external_id: "taken-meanwhile").count).to eq(1)
      end

      it "re-renders the edit form with the error" do
        llm_model = create(:llm_model, :manual, inference_provider: provider, external_id: "hand-typed")

        patch llm_model_path(llm_model), params: { llm_model: { external_id: "taken-meanwhile" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include(taken)
        expect(llm_model.reload.external_id).to eq("hand-typed")
      end
    end

    # Administrator verdicts outlive the discovered models a deployment change
    # purges, so an identifier no model owns can still carry some.
    describe "renaming onto an identifier with leftover verdicts" do
      let(:llm_model) { create(:llm_model, :manual, inference_provider: provider, external_id: "hand-typed") }

      before do
        %w[hand-typed purged].each do |model_id|
          create(:llm_capability_verdict, inference_provider: provider, model_id:, capability: "vision", state: "supported",
                                          source: "admin")
        end
      end

      it "re-renders the edit form saying the assertions conflict, not that the name is taken" do
        patch llm_model_path(llm_model), params: { llm_model: { external_id: "purged" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body)
          .to include(I18n.t("activerecord.errors.models.llm_model.attributes.external_id.conflicting_capabilities"))
        expect(response.body).not_to include(I18n.t("activerecord.errors.messages.taken"))
        expect(llm_model.reload.external_id).to eq("hand-typed")
        expect(provider.capability_verdicts.for_model("hand-typed").count).to eq(1)
      end
    end

    describe "how an inherited capability verdict is shown" do
      let!(:llm_model) { create(:llm_model, :manual, inference_provider: provider, external_id: "qwen3.6-27b") }

      # The blank option names what applies while nothing is asserted here, so
      # that choosing it is understood as "follow the server" rather than as an
      # assertion of ignorance.
      it "offers to inherit the value the server reports" do
        create(:llm_capability_verdict, inference_provider: provider, model_id: "qwen3.6-27b", capability: "function_calling",
                                        state: "supported", source: "metadata")

        get edit_llm_model_path(llm_model)

        expect(response.body).to include("Inherit from server (supported)")
      end

      it "says the server has not verified it when nothing is known" do
        get edit_llm_model_path(llm_model)

        expect(response.body).to include("Inherit from server (not verified)")
      end

      # An administrator's own assertion is loaded into the field, so the blank
      # option must not claim it as inherited.
      it "does not present an administrator's own assertion as inherited" do
        create(:llm_capability_verdict, inference_provider: provider, model_id: "qwen3.6-27b", capability: "function_calling",
                                        state: "supported", source: "admin")

        get edit_llm_model_path(llm_model)

        expect(response.body).to include("Inherit from server (not verified)")
        expect(response.body).not_to include("Inherit from server (supported)")
      end
    end
  end

  describe "choosing the default models" do
    let!(:provider) { create(:inference_provider, :with_models, title: "A first", base_url:) }
    let!(:other_provider) { create(:inference_provider, title: "Elsewhere", base_url: "https://elsewhere.example/v1") }
    let!(:other_model) { create(:llm_model, inference_provider: other_provider, external_id: "llama4-8b") }
    let(:connection) { LlmConnection.current }

    def blank_model_field(attribute)
      Nokogiri::HTML(response.parsed_body.to_s).at_css("input[type='hidden'][name='llm_connection[#{attribute}]']")
    end

    before { login_as admin }

    it "asks for a provider first, offering every one of them and none" do
      get llm_models_path

      names = JSON.parse(default_models_picker(:default_chat_provider_id)["data-items"]).pluck("name")
      expect(names).to eq(["(none)", "A first", "Elsewhere"])
      expect(default_models_picker(:default_chat_provider_id)["data-focus-directly"]).to eq("false")
      expect(default_models_picker(:default_chat_model_id)).to be_nil
      expect(blank_model_field(:default_chat_model_id)["value"]).to eq("")
    end

    it "shows the provider of a stored default, and only the models of that provider" do
      connection.update!(default_chat_model: other_model)

      get llm_models_path

      expect(selected_in_default_models(:default_chat_provider_id)).to eq(other_provider.id)
      expect(selected_in_default_models(:default_chat_model_id)).to eq(other_model.id)
      expect(offered_default_models).to contain_exactly("llama4-8b")
    end

    it "offers the models of a picked provider by their name alone, without saving" do
      refresh_defaults(default_chat_provider_id: other_provider.id)

      expect(response).to have_http_status(:ok)
      names = JSON.parse(default_models_picker(:default_chat_model_id)["data-items"]).pluck("name")
      expect(names).to eq(["(none)", "llama4-8b"])
      expect(connection.reload.default_chat_model).to be_nil
    end

    it "forgets a model of the provider left behind, without saving" do
      connection.update!(default_chat_model: other_model)

      refresh_defaults(default_chat_provider_id: provider.id, default_chat_model_id: other_model.id)

      expect(selected_in_default_models(:default_chat_model_id)).to be_nil
      expect(offered_default_models).to contain_exactly("qwen3.6-27b", "bge-m3")
      expect(connection.reload.default_chat_model).to eq(other_model)
    end

    it "keeps the model when its own provider is posted" do
      refresh_defaults(default_chat_provider_id: other_provider.id, default_chat_model_id: other_model.id)

      expect(selected_in_default_models(:default_chat_model_id)).to eq(other_model.id)
    end

    it "offers no model once no provider is picked, and saving that clears the default" do
      connection.update!(default_chat_model: other_model)

      refresh_defaults(default_chat_provider_id: "", default_chat_model_id: other_model.id)

      expect(default_models_picker(:default_chat_model_id)).to be_nil
      expect(blank_model_field(:default_chat_model_id)["value"]).to eq("")

      patch defaults_llm_models_path, params: { llm_connection: { default_chat_model_id: "" } }

      expect(connection.reload.default_chat_model).to be_nil
    end

    it "lets the two defaults come from different providers",
       with_flag: { llm_connection: true, semantic_search: true } do
      embedding_model = provider.models.find_by!(external_id: "bge-m3")
      create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings",
                                      state: "supported", source: "probe")

      refresh_defaults(default_chat_provider_id: other_provider.id, default_chat_model_id: other_model.id,
                       default_embedding_provider_id: provider.id, default_embedding_model_id: embedding_model.id)

      expect(selected_in_default_models(:default_chat_model_id)).to eq(other_model.id)
      expect(selected_in_default_models(:default_embedding_model_id)).to eq(embedding_model.id)

      patch defaults_llm_models_path,
            params: { llm_connection: { default_chat_model_id: other_model.id, default_embedding_model_id: embedding_model.id } }

      expect(connection.reload).to have_attributes(default_chat_model: other_model, default_embedding_model: embedding_model)
    end

    it "stays with the list it was opened from" do
      post refresh_defaults_llm_models_path(inference_provider_id: other_provider.id),
           params: { llm_connection: { default_chat_model_id: "", default_chat_provider_id: provider.id } },
           headers: { "Accept" => "text/vnd.turbo-stream.html" }

      form = Nokogiri::HTML(response.parsed_body.to_s).at_css("[data-test-selector='llm-connection--defaults-form']")
      expect(form["action"]).to eq(defaults_llm_models_path(inference_provider_id: other_provider.id))
    end

    it "is refused for a non-admin" do
      login_as create(:user)

      refresh_defaults(default_chat_provider_id: provider.id)

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "the model of the text assistant" do
    let(:link) { "[data-test-selector='llm-connection--defaults-form'] a[href='#{admin_text_actions_path}']" }

    before do
      login_as admin
      create(:inference_provider, :with_models, base_url:, default_chat_model_identifier: "qwen3.6-27b")
    end

    it "points to the page it is set on", with_flag: { llm_connection: true, ai_text_actions: true } do
      get llm_models_path

      expect(page).to have_css(link, text: "text assistant")
      expect(page).to have_no_css("#{link}[target='_blank']")
    end

    it "points nowhere while the text actions are off", with_flag: { llm_connection: true, ai_text_actions: false } do
      get llm_models_path

      expect(page).to have_no_css(link)
    end
  end

  describe "PATCH /admin/llm_models/defaults" do
    let!(:provider) { create(:inference_provider, :with_models, base_url:) }
    let(:connection) { LlmConnection.current }
    let(:chat_model) { provider.models.find_by(external_id: "qwen3.6-27b") }

    before { login_as admin }

    it "stores the default chat model without contacting the server" do
      patch defaults_llm_models_path, params: { llm_connection: { default_chat_model_id: chat_model.id } }

      expect(response).to redirect_to(llm_models_path(inference_provider_id: provider.id))
      expect(connection.reload.default_chat_model).to eq(chat_model)
      expect(flash[:notice]).to eq(I18n.t("admin.llm_models.defaults.success"))
      expect(a_request(:get, "#{base_url}/models")).not_to have_been_made
    end

    it "refuses a model the server does not offer" do
      patch defaults_llm_models_path,
            params: { llm_connection: { default_chat_model_id: LlmModel.maximum(:id).to_i + 1 } }

      expect(connection.reload.default_chat_model_id).to be_nil
      expect(flash[:error]).to be_present
    end

    it "stores the default embedding model" do
      create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings",
                                      state: "supported", source: "probe")

      patch defaults_llm_models_path,
            params: { llm_connection: { default_embedding_model_id: provider.models.find_by(external_id: "bge-m3").id } }

      expect(connection.reload.default_embedding_model.external_id).to eq("bge-m3")
    end

    it "refuses a model the server has ruled out" do
      create(:llm_capability_verdict, inference_provider: provider, model_id: "qwen3.6-27b", capability: "embeddings",
                                      state: "unsupported", source: "probe")

      patch defaults_llm_models_path,
            params: { llm_connection: { default_embedding_model_id: provider.models.find_by(external_id: "qwen3.6-27b").id } }

      expect(connection.reload.default_embedding_model_id).to be_nil
      expect(flash[:error]).to be_present
    end

    # Nothing has probed the row: refusing here would break provisioning from the
    # environment, where the same configuration passes on an empty catalogue.
    it "accepts a model nothing has ruled out" do
      patch defaults_llm_models_path,
            params: { llm_connection: { default_embedding_model_id: provider.models.find_by(external_id: "qwen3.6-27b").id } }

      expect(connection.reload.default_embedding_model.external_id).to eq("qwen3.6-27b")
    end

    it "refuses a default the environment owns" do
      connection.update_columns(env_provisioned_at: Time.current)
      allow(Setting).to receive(:llm_connection).and_return({ "base_url" => base_url })

      patch defaults_llm_models_path, params: { llm_connection: { default_chat_model_id: chat_model.id } }

      expect(connection.reload.default_chat_model_id).to be_nil
      expect(flash[:error]).to include(I18n.t("activerecord.errors.messages.configured_via_env"))
    end

    it "stores a default while the environment's values have not been applied yet" do
      allow(Setting).to receive(:llm_connection).and_return({ "base_url" => base_url })

      patch defaults_llm_models_path, params: { llm_connection: { default_chat_model_id: chat_model.id } }

      expect(connection.reload.default_chat_model).to eq(chat_model)
      expect(flash[:notice]).to eq(I18n.t("admin.llm_models.defaults.success"))
    end

    it "is refused to a non-admin" do
      login_as create(:user)

      patch defaults_llm_models_path, params: { llm_connection: { default_chat_model_id: chat_model.id } }

      expect(response).to have_http_status(:forbidden)
      expect(connection.reload.default_chat_model_id).to be_nil
    end
  end
end
