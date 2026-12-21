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

RSpec.describe ApplicationController, "stale session handling" do # rubocop:disable RSpec/SpecFilePathFormat
  let(:user) { create(:user) }

  controller do
    authorization_checked! :index

    def index
      render plain: "OK"
    end
  end

  before do
    @routes.draw { get "/anonymous/index" } # rubocop:disable RSpec/InstanceVariable
    session.merge!(session_value_for(user))
  end

  context "when the session user is active", with_settings: { login_required?: false } do
    it "keeps the session and does not clear the site data" do
      get :index

      expect(response).to have_http_status(:ok)
      expect(response.headers).not_to have_key("Clear-Site-Data")
      expect(session[:user_id]).to eq(user.id)
    end
  end

  context "when the session user has been locked" do
    before do
      user.lock
      user.save!
    end

    context "and login is not required", with_settings: { login_required?: false } do
      it "resets the session and clears the site data" do
        get :index

        expect(response).to have_http_status(:ok)
        expect(response.headers["Clear-Site-Data"]).to eq('"storage"')
        expect(session[:user_id]).to be_nil
      end

      it "clears the site data only once" do
        get :index
        expect(response.headers["Clear-Site-Data"]).to eq('"storage"')

        get :index
        expect(response.headers).not_to have_key("Clear-Site-Data")
      end
    end

    context "and login is required", with_settings: { login_required?: true } do
      before { allow(controller).to receive(:login_back_url).and_return("/") }

      it "clears the site data and redirects to the login page" do
        get :index

        expect(response).to redirect_to(signin_path(back_url: "/"))
        expect(response.headers["Clear-Site-Data"]).to eq('"storage"')
        expect(session[:user_id]).to be_nil
      end
    end

    context "with a relative URL root",
            with_config: { rails_relative_url_root: "/openproject" },
            with_settings: { login_required?: false } do
      it "resets the session without clearing the site data" do
        get :index

        expect(response).to have_http_status(:ok)
        expect(response.headers).not_to have_key("Clear-Site-Data")
        expect(session[:user_id]).to be_nil
      end
    end
  end

  context "when the session user no longer exists", with_settings: { login_required?: false } do
    before { user.destroy! }

    it "resets the session and clears the site data" do
      get :index

      expect(response).to have_http_status(:ok)
      expect(response.headers["Clear-Site-Data"]).to eq('"storage"')
      expect(session[:user_id]).to be_nil
    end
  end
end
