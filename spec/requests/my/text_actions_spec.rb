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

RSpec.describe "My text actions", :skip_csrf,
               type: :rails_request, with_ee: %i[text_assistant],
               with_flag: { ai_text_actions: true } do
  shared_let(:user) { create(:user) }
  shared_let(:other_user) { create(:user) }
  shared_let(:type) { create(:type) }

  let(:turbo_stream_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

  current_user { user }

  describe "GET /my/text_actions" do
    let!(:own_action) { create(:ai_text_action, label: "Friendly bug reply", user:) }
    let!(:instance_action) { create(:ai_text_action, label: "Fix grammar") }
    let!(:foreign_action) { create(:ai_text_action, label: "Someone else's", user: other_user) }

    it "lists only the user's own personal actions" do
      get my_text_actions_path

      expect(response).to have_http_status(:ok)
      expect(page).to have_test_selector("text-action-row-#{own_action.id}")
      expect(page).to have_no_test_selector("text-action-row-#{instance_action.id}")
      expect(page).to have_no_test_selector("text-action-row-#{foreign_action.id}")
      expect(page).to have_test_selector("add-text-action-button")
    end

    it "points the list at the personal routes" do
      get my_text_actions_path

      expect(response.body).to include(edit_my_text_action_path(own_action))
      expect(response.body).to include(toggle_my_text_action_path(own_action))
      expect(response.body).to include("/my/text_actions/{id}/drop")
      expect(response.body).not_to include("/admin/text_actions")
    end

    it "shows the menu entry" do
      get my_text_actions_path

      expect(page).to have_css("#menu-sidebar a[href$='#{my_text_actions_path}']", text: I18n.t("menus.my.text_actions"))
    end

    context "without personal actions" do
      let!(:own_action) { nil }

      it "renders the personal blank slate" do
        get my_text_actions_path

        expect(page).to have_text(I18n.t("admin.text_actions.index_component.personal_blank_slate.title"))
      end
    end

    context "when user-defined actions are disallowed", with_settings: { ai_text_actions_user_defined: false } do
      it "explains it instead of listing the actions and hides the menu entry" do
        get my_text_actions_path

        expect(response).to have_http_status(:ok)
        expect(page).to have_test_selector("personal-text-actions-disallowed-banner")
        expect(page).to have_no_test_selector("text-action-row-#{own_action.id}")
        expect(page).to have_no_test_selector("add-text-action-button")
        expect(page).to have_no_css("#menu-sidebar a[href$='#{my_text_actions_path}']")
      end
    end
  end

  describe "POST /my/text_actions" do
    it "creates a personal action for the user at the end of their list" do
      create(:ai_text_action, user:)
      create(:ai_text_action)

      post my_text_actions_path,
           params: {
             ai_text_action: {
               label: "Shorten",
               prompt: "Shorten this to three sentences.",
               usage_scope: "specific_work_package_types",
               type_ids: ["", type.id.to_s]
             }
           }

      expect(response).to redirect_to(my_text_actions_path)

      action = AI::TextAction.find_by!(label: "Shorten")
      expect(action).to have_attributes(user:, position: 2, types: [type])
    end

    it "ignores an owner in the parameters" do
      post my_text_actions_path,
           params: { ai_text_action: { label: "Shorten", prompt: "Shorten.", user_id: other_user.id } }

      expect(AI::TextAction.find_by!(label: "Shorten").user).to eq(user)
    end

    it "re-renders the form on validation errors" do
      post my_text_actions_path, params: { ai_text_action: { label: "", prompt: "Shorten." } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(AI::TextAction.count).to eq(0)
    end
  end

  describe "GET /my/text_actions/new" do
    it "renders the form posting to the personal routes" do
      get new_my_text_action_path

      expect(response).to have_http_status(:ok)
      expect(page).to have_css("form[action='#{my_text_actions_path}']")
    end
  end

  describe "PATCH /my/text_actions/:id" do
    let!(:action) { create(:ai_text_action, user:) }

    it "updates the action" do
      patch my_text_action_path(action), params: { ai_text_action: { label: "Renamed" } }

      expect(response).to redirect_to(my_text_actions_path)
      expect(action.reload.label).to eq("Renamed")
    end
  end

  describe "DELETE /my/text_actions/:id" do
    let!(:action) { create(:ai_text_action, user:) }

    it "deletes the action" do
      delete my_text_action_path(action)

      expect(response).to redirect_to(my_text_actions_path)
      expect(AI::TextAction.where(id: action.id)).not_to exist
    end
  end

  describe "GET /my/text_actions/:id/deletion_dialog" do
    let!(:action) { create(:ai_text_action, label: "Make concise", user:) }

    it "renders the danger dialog deleting through the personal route" do
      get deletion_dialog_my_text_action_path(action), headers: turbo_stream_headers

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Make concise", my_text_action_path(action))
    end
  end

  describe "POST /my/text_actions/:id/toggle" do
    let!(:action) { create(:ai_text_action, user:) }

    it "deactivates the action" do
      post toggle_my_text_action_path(action), params: { value: "0" }

      expect(response).to have_http_status(:ok)
      expect(action.reload).not_to be_active
    end
  end

  describe "PUT /my/text_actions/disable_all" do
    let!(:action) { create(:ai_text_action, user:) }
    let!(:instance_action) { create(:ai_text_action) }
    let!(:foreign_action) { create(:ai_text_action, user: other_user) }

    it "disables only the user's own actions" do
      put disable_all_my_text_actions_path, headers: turbo_stream_headers

      expect(response).to have_http_status(:ok)
      expect(action.reload).not_to be_active
      expect(instance_action.reload).to be_active
      expect(foreign_action.reload).to be_active
    end
  end

  describe "actions the user does not own" do
    let!(:instance_action) { create(:ai_text_action) }
    let!(:foreign_action) { create(:ai_text_action, user: other_user) }

    it "cannot be edited, toggled or deleted" do
      [instance_action, foreign_action].each do |action|
        get edit_my_text_action_path(action)
        expect(response).to have_http_status(:not_found)

        post toggle_my_text_action_path(action), params: { value: "0" }
        expect(response).to have_http_status(:not_found)

        delete my_text_action_path(action)
        expect(response).to have_http_status(:not_found)

        expect(action.reload).to be_active
      end
    end
  end

  context "when user-defined actions are disallowed", with_settings: { ai_text_actions_user_defined: false } do
    let!(:action) { create(:ai_text_action, user:) }

    it "forbids changes and keeps the actions" do
      post toggle_my_text_action_path(action), params: { value: "0" }
      expect(response).to have_http_status(:forbidden)

      post my_text_actions_path, params: { ai_text_action: { label: "Shorten", prompt: "Shorten." } }
      expect(response).to have_http_status(:forbidden)

      expect(action.reload).to be_active
      expect(AI::TextAction.count).to eq(1)
    end
  end

  context "without an enterprise token", with_ee: false do
    it "responds with 404" do
      get my_text_actions_path
      expect(response).to have_http_status(:not_found)
    end
  end

  context "when the feature flag is inactive", with_flag: { ai_text_actions: false } do
    it "responds with 404" do
      get my_text_actions_path
      expect(response).to have_http_status(:not_found)
    end
  end

  context "when not logged in" do
    current_user { User.anonymous }

    it "requires a login" do
      get my_text_actions_path
      expect(response).to redirect_to(%r{/login})
    end
  end
end
