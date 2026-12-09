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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"

RSpec.describe "New project settings", :skip_csrf, type: :rails_request do
  let(:user) { create(:admin) }

  before do
    login_as(user)
  end

  describe "POST /admin/settings/new_project/form" do
    let(:response_page) { Capybara.string(Nokogiri::HTML4(response.body)) } # rubocop:disable Rails/ResponseParsedBody

    before do
      post "/admin/settings/new_project/form",
           params: { settings: { default_projects_modules: %w[backlogs] } },
           as: :turbo_stream
    end

    it "renders the form with the dependencies of the submitted modules locked" do
      expect(response).to have_http_status(:ok)
      expect(response_page).to have_css "turbo-stream[action=replace][target=new-project-settings-form]", visible: :all
      expect(response_page).to have_field "Boards", checked: true, disabled: true, visible: :all
      expect(response_page)
        .to have_css "input[type=hidden][name='settings[default_projects_modules][]'][value=board_view]", visible: :all
      expect(response_page).to have_css "#new-project-settings-form", count: 1, visible: :all
    end

    context "when not an admin" do
      let(:user) { create(:user) }

      it "is forbidden" do
        expect(response).to have_http_status(:forbidden)
      end
    end
  end

  describe "PATCH /admin/settings/new_project" do
    before do
      Setting.default_projects_modules = %w[backlogs board_view work_package_tracking]
    end

    it "keeps a locked module whose dependent module was unchecked in the same edit" do
      patch "/admin/settings/new_project",
            params: { settings: { default_projects_modules: %w[board_view work_package_tracking] } }

      RequestStore.clear!
      expect(Setting.default_projects_modules).to contain_exactly("board_view", "work_package_tracking")
    end
  end
end
