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
require_relative "../support/pages/resource_planner_views/work_package_list"

RSpec.describe "Reordering a hand-picked work packages list", :js, :selenium, with_ee: %i[resource_management] do
  shared_let(:project) { create(:project, enabled_module_names: %w[resource_management work_package_tracking]) }
  shared_let(:user) do
    create(:user, member_with_permissions: { project => %i[view_resource_planners view_work_packages] })
  end
  shared_let(:resource_planner) { create(:resource_planner, project:, principal: user) }
  shared_let(:work_packages) do
    %w[Alpha Bravo Charlie Delta Echo Foxtrot Golf Hotel India Juliett].map do |subject|
      create(:work_package, project:, subject:)
    end
  end
  shared_let(:view) do
    query = Query.new_default(project:, user:).tap do |q|
      q.name = "Hand-picked"
      q.add_filter("manual_sort", "ow", [])
      q.sort_criteria = [%w[manual_sorting asc]]
      q.save!
    end
    ResourceWorkPackageList.create!(name: "Hand-picked", parent: resource_planner, project:, principal: user, query:)
  end

  let(:list) { Pages::ResourcePlannerViews::WorkPackageList.new(resource_planner, view) }
  let(:alpha) { work_packages[0] }
  let(:bravo) { work_packages[1] }
  let(:charlie) { work_packages[2] }
  let(:middle) { work_packages[3..8] }
  let(:juliett) { work_packages[9] }

  before do
    work_packages.each_with_index do |wp, index|
      view.query.ordered_work_packages.create!(work_package: wp, position: index + 1)
    end

    login_as(user)
    list.visit!
    list.expect_page_order(*work_packages)
  end

  it "reorders by dragging, again after the list morphed, and keeps the order on reload" do
    list.drag(charlie, before: alpha)
    list.expect_page_order(charlie, alpha, bravo, *middle, juliett)
    list.expect_db_order(charlie, alpha, bravo, *middle, juliett)

    list.drag(alpha, before: juliett)
    list.expect_page_order(charlie, bravo, *middle, alpha, juliett)
    list.expect_db_order(charlie, bravo, *middle, alpha, juliett)

    page.refresh
    list.expect_page_order(charlie, bravo, *middle, alpha, juliett)
  end

  it "moves a row dropped on the list header to the top" do
    list.drag_onto_header(charlie)
    list.expect_page_order(charlie, alpha, bravo, *middle, juliett)
    list.expect_db_order(charlie, alpha, bravo, *middle, juliett)
  end

  it "reorders through the move menu" do
    list.move(alpha, "Move to bottom")
    list.expect_db_order(bravo, charlie, *middle, juliett, alpha)

    list.move(juliett, "Move to top")
    list.expect_db_order(juliett, bravo, charlie, *middle, alpha)

    list.move(bravo, "Move down")
    list.expect_db_order(juliett, charlie, bravo, *middle, alpha)

    list.move(bravo, "Move up")
    list.expect_page_order(juliett, bravo, charlie, *middle, alpha)
    list.expect_db_order(juliett, bravo, charlie, *middle, alpha)
  end
end
