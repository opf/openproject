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

RSpec.describe "Document token refresh",
               :skip_2fa_stage,
               type: :rails_request,
               with_settings: { real_time_text_collaboration_enabled: true } do
  let(:password) { "adminADMIN!" }
  let(:project) { create(:project, public: false) }
  let(:document) { create(:document, project:) }
  let(:role) { create(:project_role, permissions: %i[view_project view_documents]) }
  let!(:user) do
    create(:user, password:, password_confirmation: password, member_with_roles: { project => role })
  end
  let(:path) { "/projects/#{project.id}/documents/#{document.id}/refresh_token" }

  before do
    allow(Setting)
      .to receive(:collaborative_editing_hocuspocus_secret)
      .and_return("test_secret_for_encryption")
  end

  def page_csrf_token
    response.parsed_body.at_css("meta[name=csrf-token]")["content"]
  end

  def sign_in_through_login_form
    get "/login"
    form_token = response.parsed_body.at_css("input[name=authenticity_token]")["value"]
    post "/login", params: { username: user.login, password:, authenticity_token: form_token }
    get "/projects/#{project.id}"
    page_csrf_token
  end

  def request_token(csrf_token:, user_id: user.id)
    headers = { "ACCEPT" => "application/json", "CONTENT_TYPE" => "application/json" }
    headers["X-CSRF-Token"] = csrf_token if csrf_token
    post user_id ? "#{path}?user_id=#{user_id}" : path, headers:
  end

  def end_session_on_server
    Sessions::UserSession.for_user(user).delete_all
  end

  context "with a valid session and access" do
    it "responds with 200 and an encrypted token with its lifetime" do
      request_token(csrf_token: sign_in_through_login_form)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include("encrypted_token", "expires_in_seconds")
    end

    it "responds with 200 with the token refresh marker" do
      request_token(csrf_token: sign_in_through_login_form)

      expect(response.headers["X-OpenProject-Token-Refresh"]).to eq("1")
    end
  end

  context "with a valid session and without the id of the user the page was rendered for" do
    it "responds with 401" do
      request_token(csrf_token: sign_in_through_login_form, user_id: nil)

      expect(response).to have_http_status(:unauthorized)
      expect(response.headers["X-OpenProject-Token-Refresh"]).to eq("1")
    end
  end

  context "with a valid session and the id of a different user" do
    it "responds with 401" do
      other_user = create(:user)

      request_token(csrf_token: sign_in_through_login_form, user_id: other_user.id)

      expect(response).to have_http_status(:unauthorized)
      expect(response.headers["X-OpenProject-Token-Refresh"]).to eq("1")
    end
  end

  context "when the user is no longer a member of the private project" do
    it "responds with 404 with the token refresh marker" do
      csrf_token = sign_in_through_login_form
      Member.where(user_id: user.id).destroy_all

      request_token(csrf_token:)

      expect(response).to have_http_status(:not_found)
      expect(response.headers["X-OpenProject-Token-Refresh"]).to eq("1")
    end
  end

  context "when the member's role lacks view_documents" do
    let(:role) { create(:project_role, permissions: %i[view_project]) }

    it "responds with 403 with the token refresh marker" do
      request_token(csrf_token: sign_in_through_login_form)

      expect(response).to have_http_status(:forbidden)
      expect(response.headers["X-OpenProject-Token-Refresh"]).to eq("1")
    end
  end

  context "when the document does not exist" do
    let(:path) { "/projects/#{project.id}/documents/999999/refresh_token" }

    it "responds with 404 with the token refresh marker" do
      request_token(csrf_token: sign_in_through_login_form)

      expect(response).to have_http_status(:not_found)
      expect(response.headers["X-OpenProject-Token-Refresh"]).to eq("1")
    end
  end

  context "when the session was ended on the server and login is required", with_settings: { login_required: true } do
    it "responds with 401" do
      csrf_token = sign_in_through_login_form
      end_session_on_server

      request_token(csrf_token:)

      expect(response).to have_http_status(:unauthorized)
    end
  end

  context "when the session ended on a private project and login is not required",
          with_settings: { login_required: false } do
    it "responds with 401" do
      csrf_token = sign_in_through_login_form
      end_session_on_server

      request_token(csrf_token:)

      expect(response).to have_http_status(:unauthorized)
    end
  end

  context "when login is not required and the project is public",
          with_settings: { login_required: false } do
    let(:project) { create(:project, public: true) }

    before { create(:anonymous_role, permissions: %i[view_project view_documents]) }

    it "responds with 401 when the session of the user the page was rendered for has ended" do
      csrf_token = sign_in_through_login_form
      end_session_on_server

      request_token(csrf_token:)

      expect(response).to have_http_status(:unauthorized)
    end

    it "responds with 200 to an anonymous reader the page was rendered for" do
      get "/projects/#{project.id}"

      request_token(csrf_token: page_csrf_token, user_id: User.anonymous.id)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include("encrypted_token")
    end
  end

  context "when the request carries no valid CSRF token" do
    it "responds with 401" do
      sign_in_through_login_form

      request_token(csrf_token: nil)

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
