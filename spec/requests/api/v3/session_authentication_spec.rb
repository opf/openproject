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

RSpec.describe "API v3 authentication with a browser session", :skip_2fa_stage, :skip_csrf,
               type: :rails_request do
  let(:password) { "Password123!" }
  let(:user) { create(:user, password:, password_confirmation: password, force_password_change: false) }
  let(:request_headers) { { "Accept" => "application/hal+json" } }
  let(:parsed_response) do
    # parsed_body does not know the application/hal+json content type of API v3.
    JSON.parse(response.body) # rubocop:disable Rails/ResponseParsedBody
  end

  let(:cookie_name) { OpenProject::Configuration["session_cookie_name"] }
  let(:browser_session_ids) { Sessions::UserSession.for_user(user).pluck(:id) }

  before do
    post "/login", params: { username: user.login, password: }
    browser_session_ids
  end

  shared_examples "invalidates the stale session" do |status_after_reset:|
    it "resets the stale session and clears the site data only once" do
      expect(browser_session_ids).to be_one

      expect { get "/api/v3/users/me", headers: request_headers }
        .to change { cookies[cookie_name] }
        .and change(Sessions::UserSession.non_user, :count).by(1)

      expect(response.headers["Clear-Site-Data"]).to eq('"storage"')
      expect(Sessions::UserSession.where(id: browser_session_ids)).not_to exist

      expect { get "/api/v3/users/me", headers: request_headers }
        .not_to change(Sessions::UserSession, :count)

      expect(response).to have_http_status(status_after_reset)
      expect(response.headers).not_to have_key("Clear-Site-Data")
    end

    context "with a relative URL root", with_config: { rails_relative_url_root: "/openproject" } do
      it "resets the stale session without clearing the site data" do
        expect { get "/api/v3/users/me", headers: request_headers }
          .to change(Sessions::UserSession.non_user, :count).by(1)

        expect(response.headers).not_to have_key("Clear-Site-Data")
        expect(Sessions::UserSession.where(id: browser_session_ids)).not_to exist
      end
    end
  end

  shared_examples "treats the request as anonymous" do
    context "when login is not required", with_settings: { login_required: false } do
      it "responds as for the anonymous user" do
        get "/api/v3/users/me", headers: request_headers

        expect(response).to have_http_status(:ok)
        expect(parsed_response["id"]).to eq(User.anonymous.id)
      end

      it_behaves_like "invalidates the stale session", status_after_reset: :ok
    end

    context "when login is required", with_settings: { login_required: true } do
      it "responds with unauthenticated" do
        get "/api/v3/users/me", headers: request_headers

        expect(response).to have_http_status(:unauthorized)
        expect(parsed_response["errorIdentifier"]).to eq("urn:openproject-org:api:v3:errors:Unauthenticated")
      end

      it_behaves_like "invalidates the stale session", status_after_reset: :unauthorized
    end
  end

  context "with an active user" do
    it "authenticates the session user without clearing the site data" do
      expect { get "/api/v3/users/me", headers: request_headers }
        .not_to change(Sessions::UserSession, :count)

      expect(response).to have_http_status(:ok)
      expect(response.headers).not_to have_key("Clear-Site-Data")
      expect(response.headers).not_to have_key("Set-Cookie")
      expect(parsed_response["id"]).to eq(user.id)
    end
  end

  context "with a locked user" do
    before do
      user.lock
      user.save!
    end

    it_behaves_like "treats the request as anonymous"
  end

  context "with a locked admin" do
    let(:user) { create(:admin, password:, password_confirmation: password, force_password_change: false) }

    before do
      user.lock
      user.save!
    end

    it_behaves_like "treats the request as anonymous"
  end

  context "with a deleted user" do
    before do
      user.destroy!
    end

    it_behaves_like "treats the request as anonymous"
  end
end
