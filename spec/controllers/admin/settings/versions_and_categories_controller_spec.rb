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

RSpec.describe Admin::Settings::VersionsAndCategoriesController do
  shared_let(:admin) { create(:admin) }

  current_user { admin }

  describe "GET #show" do
    it "renders the show template" do
      get :show

      expect(response).to have_http_status(:ok)
      expect(response).to render_template(:show)
    end

    context "with the multiple categories feature flag off", with_flag: { work_package_multiple_categories: false } do
      it "assigns the planned categories state" do
        get :show

        expect(assigns(:page_component).categories_state).to eq(:planned)
      end

      context "and the setting on", with_settings: { work_package_multiple_categories: true } do
        it "still assigns the planned categories state" do
          get :show

          expect(assigns(:page_component).categories_state).to eq(:planned)
        end
      end
    end

    context "with the multiple categories feature flag on", with_flag: { work_package_multiple_categories: true } do
      context "and the setting off", with_settings: { work_package_multiple_categories: false } do
        it "assigns the action required categories state" do
          get :show

          expect(assigns(:page_component).categories_state).to eq(:action_required)
        end
      end

      context "and the setting on", with_settings: { work_package_multiple_categories: true } do
        it "assigns the completed categories state" do
          get :show

          expect(assigns(:page_component).categories_state).to eq(:completed)
        end
      end
    end

    context "when the current user is not an admin" do
      current_user { create(:user) }

      it "renders 403" do
        get :show

        expect(response).to have_http_status(:forbidden)
      end
    end
  end

  # Persisted rather than stubbed so the request's write is observable.
  describe "POST #enable_multiple_versions" do
    let(:component_target) { "work-packages-admin-settings-versions-and-categories-component" }

    before { Setting.work_package_multiple_versions = false }

    it "flips the setting and streams the page in the completed state" do
      expect do
        post :enable_multiple_versions, format: :turbo_stream
      end.to change(Setting, :work_package_multiple_versions?).from(false).to(true)

      expect(response).to have_http_status(:ok)
      expect(response).to have_turbo_stream(action: "replace", target: component_target)
      expect(response.body).to include("Recent changes")
    end

    context "when the setting is already on" do
      before { Setting.work_package_multiple_versions = true }

      it "is a no-op and streams the completed state" do
        expect do
          post :enable_multiple_versions, format: :turbo_stream
        end.not_to change(Setting, :work_package_multiple_versions?).from(true)

        expect(response).to have_turbo_stream(action: "replace", target: component_target)
        expect(response.body).to include("Recent changes")
      end
    end

    context "when categories is already on", with_flag: { work_package_multiple_categories: true } do
      before { Setting.work_package_multiple_categories = true }

      it "streams the merged recent changes" do
        post :enable_multiple_versions, format: :turbo_stream

        expect(response).to have_turbo_stream(action: "replace", target: component_target)
        expect(response.body.scan("Recent changes").size).to eq(1)
        expect(response.body).to include("The “Category” field has now been renamed “Categories” and allows multiple values.")
        expect(response.body).not_to include("There are important upcoming changes")
      end
    end

    context "when the current user is not an admin" do
      current_user { create(:user) }

      it "renders 403 and leaves the setting off" do
        expect do
          post :enable_multiple_versions, format: :turbo_stream
        end.not_to change(Setting, :work_package_multiple_versions?).from(false)

        expect(response).to have_http_status(:forbidden)
      end
    end

    context "when the setting is not writable" do
      before do
        allow(Settings::Definition[:work_package_multiple_versions])
          .to receive_messages(writable?: false, value: false)
      end

      it "leaves the setting off, logs the failure, and streams the action_required state" do
        allow(Rails.logger).to receive(:error)

        expect do
          post :enable_multiple_versions, format: :turbo_stream
        end.not_to change(Setting, :work_package_multiple_versions?).from(false)

        expect(Rails.logger).to have_received(:error).with(/not writable/i)
        expect(response).to have_turbo_stream(action: "replace", target: component_target)
        expect(response.body).to include("Action required")
      end

      it "streams an error flash carrying the failure message" do
        post :enable_multiple_versions, format: :turbo_stream

        expect(response).to have_turbo_stream(action: "flash")
        expect(response.body).to match(/not writable/i)
        expect(Setting.work_package_multiple_versions?).to be(false)
      end
    end
  end

  describe "GET #confirm_dialog" do
    it "renders the dialog turbo stream" do
      get :confirm_dialog, format: :turbo_stream

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Enable multiple target versions?")
    end
  end

  describe "POST #enable_multiple_categories" do
    let(:component_target) { "work-packages-admin-settings-versions-and-categories-component" }

    context "with the feature flag off", with_flag: { work_package_multiple_categories: false } do
      it "renders 404 and leaves the setting off" do
        expect do
          post :enable_multiple_categories, format: :turbo_stream
        end.not_to change(Setting, :work_package_multiple_categories?).from(false)

        expect(response).to have_http_status(:not_found)
      end
    end

    context "with the feature flag on", with_flag: { work_package_multiple_categories: true } do
      before { Setting.work_package_multiple_categories = false }

      it "flips the setting and streams the page with the categories completed" do
        Setting.work_package_multiple_versions = false

        expect do
          post :enable_multiple_categories, format: :turbo_stream
        end.to change(Setting, :work_package_multiple_categories?).from(false).to(true)

        expect(response).to have_http_status(:ok)
        expect(response).to have_turbo_stream(action: "replace", target: component_target)
        expect(response.body).to include("The “Categories” field now allows multiple values.")
        expect(response.body).to include("There are important upcoming changes")
      end

      context "and target versions is already on" do
        before { Setting.work_package_multiple_versions = true }

        it "streams the merged recent changes" do
          post :enable_multiple_categories, format: :turbo_stream

          expect(response).to have_turbo_stream(action: "replace", target: component_target)
          expect(response.body.scan("Recent changes").size).to eq(1)
          expect(response.body).to include("The “Category” field has now been renamed “Categories” and allows multiple values.")
          expect(response.body).not_to include("There are important upcoming changes")
        end
      end

      context "and the current user is not an admin" do
        current_user { create(:user) }

        it "renders 403 and leaves the setting off" do
          expect do
            post :enable_multiple_categories, format: :turbo_stream
          end.not_to change(Setting, :work_package_multiple_categories?).from(false)

          expect(response).to have_http_status(:forbidden)
        end
      end

      context "and the setting is already on" do
        before { Setting.work_package_multiple_categories = true }

        it "is a no-op and streams the completed state" do
          expect do
            post :enable_multiple_categories, format: :turbo_stream
          end.not_to change(Setting, :work_package_multiple_categories?).from(true)

          expect(response).to have_turbo_stream(action: "replace", target: component_target)
          expect(response.body).to include("Recent changes")
        end
      end

      context "and the setting is not writable" do
        before do
          allow(Settings::Definition[:work_package_multiple_categories])
            .to receive_messages(writable?: false, value: false)
        end

        it "leaves the setting off, logs the failure, and streams the action_required state" do
          allow(Rails.logger).to receive(:error)

          expect do
            post :enable_multiple_categories, format: :turbo_stream
          end.not_to change(Setting, :work_package_multiple_categories?).from(false)

          expect(Rails.logger).to have_received(:error).with(/not writable/i)
          expect(response.body).to include("Action required")
        end

        it "streams an error flash carrying the failure message" do
          post :enable_multiple_categories, format: :turbo_stream

          expect(response).to have_turbo_stream(action: "flash")
          expect(response.body).to match(/not writable/i)
          expect(Setting.work_package_multiple_categories?).to be(false)
        end
      end
    end
  end

  describe "GET #confirm_categories_dialog" do
    context "with the feature flag off", with_flag: { work_package_multiple_categories: false } do
      it "renders 404" do
        get :confirm_categories_dialog, format: :turbo_stream

        expect(response).to have_http_status(:not_found)
      end
    end

    context "with the feature flag on", with_flag: { work_package_multiple_categories: true } do
      it "renders the dialog turbo stream" do
        get :confirm_categories_dialog, format: :turbo_stream

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Enable multiple categories?")
      end

      context "and the current user is not an admin" do
        current_user { create(:user) }

        it "renders 403" do
          get :confirm_categories_dialog, format: :turbo_stream

          expect(response).to have_http_status(:forbidden)
        end
      end
    end
  end

  describe "GET #confirm_values_dialog" do
    context "with the feature flag off", with_flag: { work_package_multiple_categories: false } do
      it "renders 404" do
        get :confirm_values_dialog, format: :turbo_stream

        expect(response).to have_http_status(:not_found)
      end
    end

    context "with the feature flag on", with_flag: { work_package_multiple_categories: true } do
      it "renders the dialog turbo stream" do
        get :confirm_values_dialog, format: :turbo_stream

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Enable multiple values?")
      end

      context "and the current user is not an admin" do
        current_user { create(:user) }

        it "renders 403" do
          get :confirm_values_dialog, format: :turbo_stream

          expect(response).to have_http_status(:forbidden)
        end
      end
    end
  end

  describe "POST #enable_multiple_values" do
    let(:component_target) { "work-packages-admin-settings-versions-and-categories-component" }

    context "with the feature flag off", with_flag: { work_package_multiple_categories: false } do
      it "renders 404 and leaves both settings off" do
        expect do
          post :enable_multiple_values, format: :turbo_stream
        end.not_to change { [Setting.work_package_multiple_versions?, Setting.work_package_multiple_categories?] }

        expect(response).to have_http_status(:not_found)
      end
    end

    context "with the feature flag on", with_flag: { work_package_multiple_categories: true } do
      before do
        Setting.work_package_multiple_versions = false
        Setting.work_package_multiple_categories = false
      end

      it "flips both settings and streams the merged recent changes" do
        post :enable_multiple_values, format: :turbo_stream

        expect(Setting.work_package_multiple_versions?).to be(true)
        expect(Setting.work_package_multiple_categories?).to be(true)
        expect(response).to have_http_status(:ok)
        expect(response).to have_turbo_stream(action: "replace", target: component_target)
        expect(response.body.scan("Recent changes").size).to eq(1)
        expect(response.body).not_to include("There are important upcoming changes")
      end

      context "and one setting is not writable" do
        before do
          allow(Setting).to receive(:work_package_multiple_categories_writable?).and_return(false)
        end

        it "changes neither setting and streams the action required state" do
          post :enable_multiple_values, format: :turbo_stream

          expect(Setting.work_package_multiple_versions?).to be(false)
          expect(Setting.work_package_multiple_categories?).to be(false)
          expect(response).to have_turbo_stream(action: "replace", target: component_target)
        end
      end

      context "and the versions setting is not writable" do
        before do
          allow(Setting).to receive(:work_package_multiple_versions_writable?).and_return(false)
        end

        it "changes neither setting and shows no error" do
          post :enable_multiple_values, format: :turbo_stream

          expect(Setting.work_package_multiple_versions?).to be(false)
          expect(Setting.work_package_multiple_categories?).to be(false)
          expect(response).not_to have_turbo_stream(action: "flash")
        end
      end

      context "and both settings are already on" do
        before do
          Setting.work_package_multiple_versions = true
          Setting.work_package_multiple_categories = true
        end

        it "keeps both on and streams the page without an error" do
          post :enable_multiple_values, format: :turbo_stream

          expect(Setting.work_package_multiple_versions?).to be(true)
          expect(Setting.work_package_multiple_categories?).to be(true)
          expect(response).to have_turbo_stream(action: "replace", target: component_target)
          expect(response).not_to have_turbo_stream(action: "flash")
        end
      end

      context "and the update fails" do
        before do
          failure = ServiceResult.failure(message: "Update exploded")
          allow(Settings::UpdateService).to receive(:new).and_return(instance_double(Settings::UpdateService, call: failure))
        end

        it "streams an error flash carrying the failure message and leaves both settings off" do
          post :enable_multiple_values, format: :turbo_stream

          expect(response).to have_turbo_stream(action: "flash")
          expect(response.body).to include("Update exploded")
          expect(Setting.work_package_multiple_versions?).to be(false)
          expect(Setting.work_package_multiple_categories?).to be(false)
        end
      end

      context "and target versions is already on" do
        before { Setting.work_package_multiple_versions = true }

        it "leaves categories off" do
          post :enable_multiple_values, format: :turbo_stream

          expect(Setting.work_package_multiple_versions?).to be(true)
          expect(Setting.work_package_multiple_categories?).to be(false)
        end
      end

      context "and the current user is not an admin" do
        current_user { create(:user) }

        it "renders 403 and leaves both settings off" do
          post :enable_multiple_values, format: :turbo_stream

          expect(Setting.work_package_multiple_versions?).to be(false)
          expect(Setting.work_package_multiple_categories?).to be(false)
          expect(response).to have_http_status(:forbidden)
        end
      end
    end
  end
end
