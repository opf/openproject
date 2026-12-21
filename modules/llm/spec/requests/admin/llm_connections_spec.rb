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

RSpec.describe "Admin LLM connection", :llm_server_helpers, :skip_csrf, :webmock,
               type: :rails_request, with_flag: { llm_connection: true } do
  let(:admin) { create(:admin) }
  let(:non_admin) { create(:user) }
  let(:base_url) { "https://example.com/v1" }
  let(:turbo_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }
  let(:enable_path) { llm_connection_path(llm_connection: { llm_features_enabled: "1" }) }
  let(:switch) { "[data-test-selector='llm-connection--switch']" }
  let(:disabled_blankslate) { "[data-test-selector='llm-connection--disabled']" }
  let(:provider_box) { "[data-test-selector='llm-inference-provider--box']" }

  describe "with the feature flag off", with_flag: { llm_connection: false } do
    before { login_as admin }

    it "does not expose the endpoints" do
      get llm_connection_path
      expect(response).to have_http_status(:not_found)

      patch llm_connection_path, params: { llm_connection: { llm_features_enabled: "1" } }
      expect(response).to have_http_status(:not_found)

      get disable_dialog_llm_connection_path, headers: turbo_headers
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /admin/llm_connection" do
    it "is not reachable for non-admins" do
      login_as non_admin
      get llm_connection_path

      expect(response).not_to have_http_status(:ok)
    end

    context "when logged in as admin" do
      before { login_as admin }

      context "with the features switched off" do
        it "says so and offers to enable them, in the header and in the blank slate" do
          get llm_connection_path

          expect(response).to have_http_status(:ok)
          expect(page).to have_css(disabled_blankslate, text: I18n.t("admin.llm_connections.disabled.title"))
          expect(page).to have_css("#{switch}[href='#{enable_path}'][data-turbo-method='patch']", text: "Enable LLM")
          expect(page).to have_css("#{disabled_blankslate} a[href='#{enable_path}'][data-turbo-method='patch']",
                                   text: "Enable LLM")
          expect(page).to have_no_css(provider_box)
          expect(response.body).not_to include("llm-settings--tabs")
        end

        it "shows the shared header description" do
          get llm_connection_path

          expect(response.body).to include(I18n.t("admin.llm_connections.header_description"))
        end

        context "with a provider" do
          before { create(:inference_provider, title: "Stored", base_url:, api_key: "sk-original") }

          it "looks the same and shows nothing of the provider" do
            get llm_connection_path

            expect(page).to have_css(disabled_blankslate)
            expect(page).to have_no_css(provider_box)
            expect(response.body).not_to include("Stored")
            expect(response.body).not_to include("sk-original")
            expect(response.body).not_to include("llm-settings--tabs")
          end
        end
      end

      context "with the features switched on and no provider", with_settings: { llm_features_enabled: true } do
        it "shows an empty provider list that leads to the first provider" do
          get llm_connection_path

          expect(page).to have_no_css(disabled_blankslate)
          expect(page).to have_css(provider_box, text: I18n.t("admin.inference_providers.box.empty_title"))
          expect(page).to have_css("#{provider_box} [data-test-selector='llm-inference-provider--blank-new-button']" \
                                   "[href='#{new_inference_provider_path}']")
        end

        it "shows the tabs" do
          get llm_connection_path

          expect(page).to have_css("[data-test-selector='llm-settings--tabs'] a[href='#{llm_models_path}']")
        end

        it "offers to disable them behind a confirmation dialog" do
          get llm_connection_path

          expect(page).to have_css("#{switch}[href='#{disable_dialog_llm_connection_path}']" \
                                   "[data-controller='async-dialog']", text: "Disable LLMs")
        end
      end

      context "with a provider and the features switched on", with_settings: { llm_features_enabled: true } do
        before { create(:inference_provider, base_url:) }

        it "shows the shared header description" do
          get llm_connection_path

          expect(response.body).to include(I18n.t("admin.llm_connections.header_description"))
          expect(page).to have_css("a[href='#{llm_models_path}']", text: "Models")
        end

        it "offers the Models tab and no Feature configuration tab" do
          get llm_connection_path

          expect(response.body).to include("llm-settings--tabs")
          expect(response.body).to include(llm_models_path)
          expect(response.body).not_to include("Feature configuration")
        end
      end

      context "when the environment sets the switch" do
        let(:hint) { I18n.t("admin.llm_connections.form.llm_features_enabled_caption_env") }

        it "keeps the disable button from doing anything and says why" do
          allow(Settings::Definition[:llm_features_enabled]).to receive_messages(writable?: false, value: true)
          create(:inference_provider, base_url:)

          get llm_connection_path

          expect(page).to have_css("button#{switch}[aria-disabled='true']", text: "Disable LLMs")
          expect(page).to have_no_css("#{switch}[href]")
          expect(response.body).to include(hint)
        end

        it "offers no way to enable and says why" do
          allow(Settings::Definition[:llm_features_enabled]).to receive_messages(writable?: false, value: false)

          get llm_connection_path

          expect(page).to have_css("button#{switch}[aria-disabled='true']", text: "Enable LLM")
          expect(page).to have_css(disabled_blankslate, text: hint)
          expect(page).to have_no_css("a[href='#{enable_path}']")
        end
      end

      context "when the environment wrote the connection" do
        before do
          create(:inference_provider, base_url:)
          create(:llm_connection, :provisioned_from_env)
          allow(Setting).to receive_messages(llm_connection: { "base_url" => base_url },
                                             llm_features_enabled?: true)
        end

        it "leaves the features switch usable" do
          get llm_connection_path

          expect(page).to have_css("#{switch}[href='#{disable_dialog_llm_connection_path}']")
        end

        it "says when the environment applied the values and what the next seed does" do
          get llm_connection_path

          expect(response.body).to include("The environment variables were applied on")
          expect(response.body).to include("The next database seed applies them again")
        end

        it "warns once the variables differ from the ones that were applied" do
          LlmConnection.current
                       .update_columns(env_fingerprint: LlmConnection.env_fingerprint("base_url" => "https://old.example/v1"))

          get llm_connection_path

          expect(response.body).to include("have changed since they were applied")
        end

        it "does not warn while the applied variables are still the current ones" do
          LlmConnection.current
                       .update_columns(env_fingerprint: LlmConnection.env_fingerprint("base_url" => base_url))

          get llm_connection_path

          expect(response.body).not_to include("have changed since they were applied")
        end
      end

      context "when the environment configures a provider that was never seeded" do
        before { allow(Setting).to receive(:llm_connection).and_return({ "base_url" => base_url }) }

        it "says that the next seed applies the variables" do
          get llm_connection_path

          expect(response.body).to include("have not been applied yet")
        end
      end

      context "when the environment no longer configures a connection it wrote" do
        before do
          create(:inference_provider, base_url:)
          create(:llm_connection, :provisioned_from_env)
        end

        it "says nothing about the environment" do
          get llm_connection_path

          expect(response.body).not_to include("environment variables")
        end
      end
    end
  end

  describe "GET /admin/llm_connection/disable_dialog" do
    it "asks for confirmation and says that the configuration is kept" do
      login_as admin

      get disable_dialog_llm_connection_path, headers: turbo_headers

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("admin.llm_connections.disable_dialog.heading"))
      expect(response.body).to include("are kept")
      expect(response.body).to include("llm_features_enabled%5D=0")
    end

    it "is refused for a non-admin" do
      login_as non_admin

      get disable_dialog_llm_connection_path, headers: turbo_headers

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "PATCH /admin/llm_connection" do
    let!(:provider) { create(:inference_provider, base_url:, api_key: "sk-test") }

    before { login_as admin }

    context "when the administrator switches LLMs on" do
      before { Setting.llm_features_enabled = false }

      let!(:models_request) { mock_llm_models_response(base_url) }

      it "switches them on without contacting the server" do
        patch llm_connection_path, params: { llm_connection: { llm_features_enabled: "1" } }

        expect(response).to have_http_status(:see_other)
        expect(Setting.llm_features_enabled?).to be(true)
        expect(flash[:notice]).to eq(I18n.t("admin.llm_connections.update.success"))
        expect(models_request).not_to have_been_made
      end
    end

    context "when the administrator switches LLMs on without a provider" do
      before do
        provider.destroy!
        Setting.llm_features_enabled = false
      end

      it "switches them on and creates no provider" do
        patch llm_connection_path, params: { llm_connection: { llm_features_enabled: "1" } }

        expect(response).to redirect_to(llm_connection_path)
        expect(Setting.llm_features_enabled?).to be(true)
        expect(InferenceProvider.count).to eq(0)
      end

      it "takes the value from the query string, as the buttons send it" do
        patch enable_path

        expect(Setting.llm_features_enabled?).to be(true)
      end
    end

    context "when the administrator switches LLMs off" do
      # Not with_settings:, which stubs Setting.[] and would hide the write.
      before { Setting.llm_features_enabled = true }

      it "confirms that the features are off" do
        patch llm_connection_path, params: { llm_connection: { llm_features_enabled: "0" } }

        expect(Setting.llm_features_enabled?).to be(false)
        expect(flash[:notice]).to eq(I18n.t("admin.llm_connections.update.disabled"))
      end

      it "keeps the provider and its key" do
        patch llm_connection_path, params: { llm_connection: { llm_features_enabled: "0" } }

        expect(provider.reload).to have_attributes(base_url:, api_key: "sk-test")
      end
    end

    context "when the features switch is set through the environment" do
      before do
        allow(Settings::Definition[:llm_features_enabled]).to receive_messages(writable?: false, value: true)
      end

      it "leaves the switch to the environment" do
        patch llm_connection_path, params: { llm_connection: { llm_features_enabled: "0" } }

        expect(response).to have_http_status(:see_other)
        expect(Setting.llm_features_enabled?).to be(true)
      end

      it "still schedules the health check" do
        allow(Llm::HealthCheckJob).to receive(:toggle_cron_job)

        patch llm_connection_path, params: { llm_connection: { llm_features_enabled: "0" } }

        expect(Llm::HealthCheckJob).to have_received(:toggle_cron_job)
      end
    end

    context "when the environment wrote the connection" do
      before do
        create(:llm_connection, :provisioned_from_env)
        Setting.llm_features_enabled = true
        allow(Setting).to receive(:llm_connection).and_return({ "base_url" => base_url })
      end

      it "saves the switch and leaves the markers alone" do
        patch llm_connection_path, params: { llm_connection: { llm_features_enabled: "0" } }

        expect(Setting.llm_features_enabled?).to be(false)
        expect(flash[:notice]).to eq(I18n.t("admin.llm_connections.update.disabled"))
        expect(LlmConnection.current).to be_configured_from_env
      end
    end

    it "leaves the server settings alone" do
      patch llm_connection_path,
            params: { llm_connection: { llm_features_enabled: "1", base_url: "https://elsewhere.example/v1",
                                        api_key: "sk-crafted" } }

      expect(provider.reload).to have_attributes(base_url:, api_key: "sk-test")
    end
  end

  describe "the default models" do
    let!(:provider) { create(:inference_provider, :with_models, base_url: "https://example.com/v1") }
    let(:connection) { LlmConnection.current }

    before { login_as admin }

    it "are chosen on the Models tab, not here" do
      patch llm_connection_path, params: { llm_connection: { default_chat_model_id: provider.models.first.id } }

      expect(connection.reload.default_chat_model_id).to be_nil
    end
  end
end
