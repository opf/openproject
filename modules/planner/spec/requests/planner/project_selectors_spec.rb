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

RSpec.describe "My space in the project selectors", type: :rails_request do
  shared_let(:user) { create(:user) }
  shared_let(:team_project) { create(:project, name: "Apollo") }
  shared_let(:role) { create(:project_role, permissions: %i[view_project]) }
  shared_let(:membership) { create(:member, project: team_project, principal: user, roles: [role]) }

  let!(:workspace) { Planner::ProjectService.new(user).call.result }
  let(:project_names) { page.all("[role=treeitem]").map { it.text.strip } }

  current_user { user }

  it "comes first in the header's project menu" do
    get "/header/projects"

    expect(project_names).to match([/My space/, /Apollo/])
  end

  it "only shows up in search results that match it" do
    get "/header/projects", params: { query: "apo" }

    expect(project_names).to contain_exactly(/Apollo/)
  end

  it "is announced to the selectors rendered in the browser" do
    get "/my/page"

    expect(response.body).to include(%(<meta name="pinned_project" content="#{workspace.id}">))
  end

  it "is not announced to other users" do
    login_as create(:admin)
    get "/my/page"

    expect(response.body).not_to include("pinned_project")
  end
end
