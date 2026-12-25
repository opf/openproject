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

RSpec.describe "Entering a module of My space", type: :rails_request do
  let!(:status) { create(:default_status) }
  let!(:priority) { create(:default_priority) }

  current_user { create(:user) }

  context "with the planner flag", with_flag: { planner: true } do
    it "creates the space on first use and leads to each module", :aggregate_failures do
      expect(Project.personal_workspaces).to be_empty

      %w[work_packages boards meetings documents wiki].each do |name|
        get planner_space_path(name)

        expect(response).to redirect_to(%r{/projects/my-space/#{name}})
      end
      expect(Project.personal_workspaces.count).to eq(1)
    end

    it "lists the modules in the user menu" do
      get home_path

      links = page.all("#op-app-header--user-menu-list a", visible: :all).map { it.text(:all).strip }
      expect(links.last(8)).to eq(%w[Dashboard Planner Activity To-dos Boards Meetings Documents Wiki])
    end
  end

  it "is not available without the planner flag" do
    get planner_space_path("boards")
    expect(response).to have_http_status(:not_found)

    get home_path
    expect(page).to have_no_css("#op-app-header--user-menu-list", text: "To-dos", visible: :all)
  end
end
