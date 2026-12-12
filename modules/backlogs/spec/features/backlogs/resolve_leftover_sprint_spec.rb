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
require_relative "../../support/pages/backlog"

RSpec.describe "Resolve leftover sprints", :js do
  shared_let(:project) { create(:project, enabled_module_names: %i[backlogs work_package_tracking]) }
  shared_let(:foreign_project) { create(:project, enabled_module_names: %i[backlogs work_package_tracking]) }
  shared_let(:default_status) { create(:default_status) }
  shared_let(:closed_status) { create(:closed_status) }

  let(:user) do
    create(:user, member_with_permissions: {
             project => %i[view_sprints view_work_packages add_work_packages edit_work_packages manage_sprint_items]
           })
  end
  let(:planning_page) { Pages::Backlog.new(project) }

  let!(:leftover_sprint) do
    create(:sprint, :active, project: foreign_project, name: "Leftover sprint",
                             start_date: Time.zone.yesterday, finish_date: 10.days.from_now.to_date)
  end
  let!(:active_sprint) do
    create(:sprint, :active, project:, name: "Own active sprint",
                             start_date: Time.zone.yesterday, finish_date: 10.days.from_now.to_date)
  end
  let!(:planned_sprint) do
    create(:sprint, project:, name: "Own planned sprint",
                    start_date: 11.days.from_now.to_date, finish_date: 21.days.from_now.to_date)
  end

  let!(:leftover_work_package) do
    create(:work_package, project:, sprint: leftover_sprint, subject: "Leftover work", position: 1)
  end
  let!(:planned_work_package) do
    create(:work_package, project:, sprint: planned_sprint, subject: "Planned work", position: 1)
  end
  let!(:backlog_work_package) { create(:work_package, project:, subject: "Backlog work", position: 1) }

  before do
    login_as(user)
    planning_page.visit!
  end

  context "when moving the work packages to a sprint of the project" do
    let!(:closed_leftover_work_package) do
      create(:work_package, project:, sprint: leftover_sprint, subject: "Closed leftover work",
                            status: closed_status, position: 2)
    end

    it "moves all of them and resolves the conflict" do
      planning_page.expect_leftover_banner
      planning_page.expect_sprint(leftover_sprint)

      planning_page.click_resolve_conflict_button(leftover_sprint)
      planning_page.expect_resolve_conflict_dialog
      planning_page.expect_sprints_to_choose_for_resolving_conflict(active_sprint, planned_sprint)
      planning_page.resolve_conflict_by_moving_to_sprint(planned_sprint.name)

      planning_page.expect_and_dismiss_flash type: :success, message: "Successful update."

      planning_page.expect_no_sprint(leftover_sprint)
      planning_page.expect_no_leftover_banner
      planning_page.expect_sprint_items_in_order(planned_sprint,
                                                 items: [leftover_work_package,
                                                         closed_leftover_work_package,
                                                         planned_work_package])
    end
  end

  context "when moving the work packages to the top of the backlog" do
    it "moves them above the existing backlog and resolves the conflict" do
      planning_page.click_resolve_conflict_button(leftover_sprint)
      planning_page.expect_resolve_conflict_dialog
      planning_page.resolve_conflict_by_moving_to_top_of_backlog

      planning_page.expect_and_dismiss_flash type: :success, message: "Successful update."

      planning_page.expect_no_sprint(leftover_sprint)
      planning_page.expect_no_leftover_banner
      planning_page.expect_inbox_items_in_order(items: [leftover_work_package, backlog_work_package])
    end
  end
end
