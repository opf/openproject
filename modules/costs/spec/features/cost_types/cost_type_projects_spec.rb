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

RSpec.describe "Cost type projects activation", :js do
  shared_let(:admin) { create(:admin) }

  let(:cost_type) { create(:cost_type, name: "Translations", for_all_projects: false) }
  let(:definition) { CostTypes::ProjectEnablement.new(subject: cost_type, user: admin) }
  let(:enable_in) { ->(project) { CostTypesProject.create!(cost_type:, project:) } }

  current_user { admin }

  it_behaves_like "a project enablement page"

  it "enables the cost type for all projects and limits it again" do
    visit definition.path(:index)

    click_link_or_button "Enable for all projects"

    expect(page).to have_text("This cost type is enabled in all projects")
    expect(page).to have_no_test_selector("project-enablement-add-button")
    expect(cost_type.reload).to be_for_all_projects

    click_link_or_button "Disable for all projects"

    expect(page).to have_test_selector("project-enablement-add-button")
    expect(cost_type.reload).not_to be_for_all_projects
  end
end
