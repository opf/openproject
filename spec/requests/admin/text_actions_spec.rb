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

RSpec.describe "Admin text actions", :skip_csrf,
               type: :rails_request, with_ee: %i[text_assistant],
               with_flag: { ai_text_actions: true } do
  shared_let(:admin) { create(:admin) }
  shared_let(:type) { create(:type) }

  let(:turbo_stream_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

  current_user { admin }

  describe "GET /admin/text_actions with the LLM connection feature",
           with_flag: { ai_text_actions: true, llm_connection: true } do
    let(:gateway) { instance_double(AI::TextTransforms::NullGateway) }

    before do
      allow(AI::TextTransforms::Gateway).to receive(:build).and_return(gateway)
      allow(gateway).to receive(:readiness).and_return(readiness)
    end

    context "when the LLM settings are disabled" do
      let(:readiness) { AI::TextTransforms::Gateway::Readiness.new(false, :no_connection) }

      it "shows a dismissible warning that links to the LLM settings" do
        get admin_text_actions_path

        expect(page).to have_test_selector("text-assistant-llm-disabled-banner", text: "are disabled")
        expect(page).to have_link(I18n.t("admin.text_actions.index.llm_disabled_button"), href: llm_connection_path)
        expect(page).to have_link("LLM settings", href: llm_connection_path)
      end
    end

    context "when the text assistant feature is switched off" do
      let(:readiness) { AI::TextTransforms::Gateway::Readiness.new(false, :feature_disabled) }

      it "shows a warning the user can dismiss, with a link that stays in the application" do
        get admin_text_actions_path

        banner = page.find(:xpath, "//x-banner[.//*[@data-test-selector='text-assistant-llm-disabled-banner']]")
        expect(banner).to have_css(".Banner-close button[data-action*='dismiss']")
        expect(banner).to have_no_css("a[target='_blank']")
      end
    end

    context "when no model is chosen for the text assistant" do
      let(:readiness) { AI::TextTransforms::Gateway::Readiness.new(false, :unbound) }

      it "shows no warning" do
        get admin_text_actions_path

        expect(page).to have_no_test_selector("text-assistant-llm-disabled-banner")
      end
    end

    context "without the LLM connection feature", with_flag: { ai_text_actions: true, llm_connection: false } do
      let(:readiness) { AI::TextTransforms::Gateway::Readiness.new(false, :no_connection) }

      it "shows no warning" do
        get admin_text_actions_path

        expect(page).to have_no_test_selector("text-assistant-llm-disabled-banner")
      end
    end

    context "when the model is ready" do
      let(:readiness) { AI::TextTransforms::Gateway::Readiness.new(true, nil) }

      it "shows no warning" do
        get admin_text_actions_path

        expect(page).to have_no_test_selector("text-assistant-llm-disabled-banner")
      end
    end
  end

  describe "GET /admin/text_actions" do
    let!(:action) { create(:ai_text_action, label: "Fix grammar") }

    it "renders the list without a global toggle" do
      get admin_text_actions_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Fix grammar")
      expect(response.body).not_to include("Enable text actions")
      expect(response.body).to include('data-test-selector="add-text-action-button"')
      expect(response.body).not_to include("text-actions-disabled-banner")
      expect(page).to have_no_test_selector("op-enterprise-banner")
    end

    it "renders the sub header with the section title" do
      get admin_text_actions_path

      expect(response.body).to include(I18n.t("admin.text_actions.index.section_title"))
    end

    context "when requested from the list frame" do
      it "renders the frame with the list and the reload wiring" do
        get admin_text_actions_path, headers: { "Turbo-Frame" => "text-actions-frame" }

        expect(response).to have_http_status(:ok)
        expect(response.body).to include('id="text-actions-frame"')
        expect(response.body).to include("Fix grammar")
        expect(response.body).to include("toggleSwitchSuccess")
      end
    end

    context "when every action is disabled" do
      let!(:action) { create(:ai_text_action, active: false) }

      it "renders the info box" do
        get admin_text_actions_path

        expect(response.body).to include(I18n.t("admin.text_actions.index_component.disabled_warning"))
      end
    end

    context "without an enterprise token", with_ee: false do
      it "renders the enterprise banner instead of the list" do
        get admin_text_actions_path

        expect(response).to have_http_status(:ok)
        expect(page).to have_test_selector("op-enterprise-banner")
        expect(page).to have_css(".op-enterprise-banner h2", text: I18n.t("ee.upsell.text_actions.title"))
        expect(page).to have_text(I18n.t("ee.upsell.text_actions.description"))
        expect(page).to have_text(/Available starting with the .*Professional/)
        expect(page).to have_no_test_selector("text-actions-list")
        expect(page).to have_css("[data-name='text_actions'] .upsell-colored")
        expect(response.body).not_to include("Fix grammar")
      end
    end
  end

  describe "GET /admin/text_actions/new" do
    it "renders the form" do
      get new_admin_text_action_path

      expect(response).to have_http_status(:ok)
      expect(page).to have_text("New text action")
    end

    it "associates the types label, caption and select panel button" do
      get new_admin_text_action_path

      label = page.find("label", text: "Work package types", visible: :all)
      button = page.find("[data-test-selector='text-action-select-types']", visible: :all)

      expect(label[:for]).to eq(button[:id])
      expect(button[:"aria-describedby"]).to be_present
    end

    it "renders the result options with Replace text checked" do
      get new_admin_text_action_path

      expect(page).to have_css("fieldset legend", text: AI::TextAction.human_attribute_name(:result_mode))
      expect(page).to have_text(I18n.t("admin.text_actions.form.result_mode_caption"))
      expect(page).to have_checked_field(I18n.t("admin.text_actions.result_modes.replace.label"))
      expect(page).to have_text(I18n.t("admin.text_actions.result_modes.replace.caption"))
      expect(page).to have_unchecked_field(I18n.t("admin.text_actions.result_modes.copy.label"))
      expect(page).to have_text(I18n.t("admin.text_actions.result_modes.copy.caption"))
    end
  end

  context "without an enterprise token", with_ee: false do
    it "redirects the form action new to the index" do
      get new_admin_text_action_path

      expect(response).to redirect_to(admin_text_actions_path)
    end

    it "redirects the write action create to the index without creating" do
      expect do
        post admin_text_actions_path,
             params: { ai_text_action: { label: "Translate", prompt: "Translate the text.",
                                         usage_scope: "all_work_package_types" } }
      end.not_to change(AI::TextAction, :count)

      expect(response).to redirect_to(admin_text_actions_path)
    end
  end

  describe "POST /admin/text_actions" do
    it "creates an action with types for the specific scope" do
      post admin_text_actions_path,
           params: {
             ai_text_action: {
               label: "Translate",
               prompt: "Translate the text.",
               usage_scope: "specific_work_package_types",
               injects_type_template: "1",
               type_ids: ["", type.id.to_s]
             }
           }

      expect(response).to redirect_to(admin_text_actions_path)

      action = AI::TextAction.find_by!(label: "Translate")
      expect(action).to be_specific_work_package_types
      expect(action).to be_injects_type_template
      expect(action.types).to eq([type])
      expect(action.position).to eq(1)
      expect(action).to be_result_mode_replace
    end

    it "creates a copy only action" do
      post admin_text_actions_path,
           params: {
             ai_text_action: {
               label: "Suggest subject",
               prompt: "Suggest a subject.",
               usage_scope: "everywhere",
               result_mode: "copy"
             }
           }

      expect(response).to redirect_to(admin_text_actions_path)
      expect(AI::TextAction.find_by!(label: "Suggest subject")).to be_result_mode_copy
    end

    describe "temperature" do
      let(:gateway) { instance_double(AI::TextTransforms::Gateway) }
      let(:options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :range, min: 0.0, max: 1.0) }

      before do
        allow(AI::TextTransforms::Gateway).to receive(:build).and_return(gateway)
        allow(gateway).to receive_messages(temperature_options: options, thinking_options: AI::TextTransforms::Gateway.new.thinking_options)
      end

      it "stores a temperature within the range of the model" do
        post admin_text_actions_path,
             params: { ai_text_action: { label: "Translate", prompt: "Translate the text.", temperature: "0.4" } }

        expect(AI::TextAction.find_by!(label: "Translate").temperature).to eq(0.4)
      end

      it "stores none for a blank field" do
        post admin_text_actions_path,
             params: { ai_text_action: { label: "Translate", prompt: "Translate the text.", temperature: "" } }

        expect(AI::TextAction.find_by!(label: "Translate").temperature).to be_nil
      end

      it "keeps a stored temperature above the range editable in the form" do
        action = create(:ai_text_action, temperature: 1.5)

        get edit_admin_text_action_path(action)

        expect(page).to have_css("input[name='ai_text_action[temperature]'][max='1.5']")
      end

      context "when the model is unknown to the registry" do
        let(:options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :free_text, min: 0.0, max: nil) }

        it "sets no upper bound for a stored temperature" do
          action = create(:ai_text_action, temperature: 0.3)

          get edit_admin_text_action_path(action)

          expect(page.find_field("ai_text_action[temperature]")[:max]).to be_nil
        end
      end

      it "keeps the stored bound when a rejected temperature is shown again" do
        action = create(:ai_text_action, temperature: 0.5)

        patch admin_text_action_path(action), params: { ai_text_action: { temperature: "1.7" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(page).to have_css("input[name='ai_text_action[temperature]'][max='1.0']")
      end

      it "rejects a temperature that is not a number" do
        post admin_text_actions_path,
             params: { ai_text_action: { label: "Translate", prompt: "Translate the text.", temperature: "NaN" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(AI::TextAction.count).to eq(0)
      end

      context "when the provider refuses a temperature while the model thinks" do
        let(:options) do
          AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :range, min: 0.0, max: 1.0, muted_by_thinking: true)
        end

        it "says that the temperature is not sent" do
          get new_admin_text_action_path

          expect(page).to have_text(I18n.t("admin.text_actions.form.temperature_muted_by_thinking"))
        end
      end

      it "rejects a temperature outside the range of the model" do
        expect do
          post admin_text_actions_path,
               params: { ai_text_action: { label: "Translate", prompt: "Translate the text.", temperature: "1.5" } }
        end.not_to change(AI::TextAction, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("must be between 0.0 and 1.0")
      end
    end

    it "drops stale type ids and template injection for the everywhere scope" do
      post admin_text_actions_path,
           params: {
             ai_text_action: {
               label: "Everywhere",
               prompt: "Do something.",
               usage_scope: "everywhere",
               injects_type_template: "1",
               type_ids: ["", type.id.to_s]
             }
           }

      expect(response).to redirect_to(admin_text_actions_path)

      action = AI::TextAction.find_by!(label: "Everywhere")
      expect(action.types).to be_empty
      expect(action).not_to be_injects_type_template
    end

    it "rejects a specific scope without types" do
      post admin_text_actions_path,
           params: {
             ai_text_action: {
               label: "Translate",
               prompt: "Translate the text.",
               usage_scope: "specific_work_package_types",
               type_ids: [""]
             }
           }

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_text("Work package types can't be blank")
      expect(AI::TextAction.count).to eq(0)
    end
  end

  describe "GET /admin/text_actions/:id/edit" do
    let!(:action) { create(:ai_text_action, :copy_only, label: "Fix grammar") }

    it "renders the form with the action's values" do
      get edit_admin_text_action_path(action)

      expect(response).to have_http_status(:ok)
      expect(page).to have_field("Label", with: "Fix grammar")
      expect(page).to have_checked_field(I18n.t("admin.text_actions.result_modes.copy.label"))
    end
  end

  describe "PATCH /admin/text_actions/:id" do
    let!(:action) { create(:ai_text_action, :for_specific_types) }

    it "updates the action and clears types when the scope is no longer specific" do
      patch admin_text_action_path(action),
            params: {
              ai_text_action: {
                label: "Renamed",
                usage_scope: "all_work_package_types",
                type_ids: action.type_ids.map(&:to_s)
              }
            }

      expect(response).to redirect_to(admin_text_actions_path)

      action.reload
      expect(action.label).to eq("Renamed")
      expect(action).to be_all_work_package_types
      expect(action.types).to be_empty
    end

    it "re-renders the form on validation errors" do
      patch admin_text_action_path(action),
            params: { ai_text_action: { label: "" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(action.reload.label).not_to eq("")
    end
  end

  describe "GET /admin/text_actions/:id/deletion_dialog" do
    let!(:action) { create(:ai_text_action, label: "Make concise") }

    it "renders the danger dialog" do
      get deletion_dialog_admin_text_action_path(action), headers: turbo_stream_headers

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Delete action")
      expect(response.body).to include("Make concise")
    end
  end

  describe "DELETE /admin/text_actions/:id" do
    let!(:action) { create(:ai_text_action, :for_specific_types) }

    it "deletes the action and its type assignments" do
      delete admin_text_action_path(action)

      expect(response).to redirect_to(admin_text_actions_path)
      expect(AI::TextAction.where(id: action.id)).not_to exist
      expect(AI::TextActionType.where(ai_text_action_id: action.id)).not_to exist
    end
  end

  describe "POST /admin/text_actions/:id/toggle" do
    let!(:action) { create(:ai_text_action, active: true) }

    it "deactivates the action" do
      post toggle_admin_text_action_path(action), params: { value: "0" }

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("application/json")
      expect(action.reload).not_to be_active
    end

    it "activates the action" do
      action.update!(active: false)

      post toggle_admin_text_action_path(action), params: { value: "1" }

      expect(response).to have_http_status(:ok)
      expect(action.reload).to be_active
    end
  end

  describe "PUT /admin/text_actions/enable_all and disable_all" do
    let!(:active_action) { create(:ai_text_action, active: true) }
    let!(:inactive_action) { create(:ai_text_action, active: false) }

    it "disables all actions and re-renders the list" do
      put disable_all_admin_text_actions_path, headers: turbo_stream_headers

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(response.body).to include('target="text_actions_list"')
      expect(AI::TextAction.active).to be_empty
    end

    it "enables all actions" do
      put enable_all_admin_text_actions_path, headers: turbo_stream_headers

      expect(response).to have_http_status(:ok)
      expect(AI::TextAction.active.ids).to contain_exactly(active_action.id, inactive_action.id)
    end
  end

  context "when not an admin" do
    let!(:action) { create(:ai_text_action) }

    current_user { create(:user) }

    it "forbids listing" do
      get admin_text_actions_path
      expect(response).to have_http_status(:forbidden)
    end

    it "forbids toggling an action" do
      post toggle_admin_text_action_path(action), params: { value: "0" }
      expect(response).to have_http_status(:forbidden)
      expect(action.reload).to be_active
    end
  end

  context "when the feature flag is inactive", with_flag: { ai_text_actions: false } do
    let!(:action) { create(:ai_text_action) }

    it "responds with 404 for the list" do
      get admin_text_actions_path
      expect(response).to have_http_status(:not_found)
    end

    it "responds with 404 for mutations without changing anything" do
      post toggle_admin_text_action_path(action), params: { value: "0" }
      expect(response).to have_http_status(:not_found)
      expect(action.reload).to be_active
    end
  end
end
