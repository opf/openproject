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

RSpec.describe "Login back_url", :skip_2fa_stage, :skip_csrf, type: :rails_request do
  let(:password) { "adminADMIN!" }
  let(:user) { create(:user, password:, password_confirmation: password, force_password_change: false) }

  %w[
    http:/example.org
    https:/example.org
    HTTPS:/example.org/foo
    javascript:/alert(1)
  ].each do |back_url|
    context "with back_url #{back_url}" do
      it "redirects to the home page after a password login" do
        post "/login", params: { username: user.login, password:, back_url: }

        expect(response).to redirect_to(home_url)
      end

      it "redirects to the home page when already logged in" do
        post "/login", params: { username: user.login, password: }
        get "/login", params: { back_url: }

        expect(response).to redirect_to(home_url)
      end
    end
  end

  it "keeps a same-host path" do
    post "/login", params: { username: user.login, password:, back_url: "/projects" }

    expect(response).to redirect_to("/projects")
  end
end
