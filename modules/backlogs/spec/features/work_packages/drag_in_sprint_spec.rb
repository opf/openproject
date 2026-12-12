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

RSpec.describe "Dragging work packages in and between sprints",
               :js, :selenium, :settings_reset do
  let!(:project) do
    create(:project,
           types: [type],
           enabled_module_names: %w(work_package_tracking backlogs))
  end
  let!(:project2) { create(:project) }
  let(:manage_sprint_items_role) do
    create(:project_role,
           permissions: %i(view_sprints
                           manage_sprint_items
                           view_work_packages
                           edit_work_packages))
  end
  let(:edit_role_without_manage_sprint_items) do
    create(:project_role,
           permissions: %i(view_sprints
                           view_work_packages
                           edit_work_packages))
  end

  let(:type) { create(:type) }

  let!(:sprint1) { create(:sprint, project:) }
  let!(:sprint2) { create(:sprint, project:) }

  let!(:sprint1_wp1) { create(:work_package, sprint: sprint1, type:, project:) }
  let!(:sprint1_wp2) { create(:work_package, sprint: sprint1, type:, project:) }
  let!(:sprint1_wp3) { create(:work_package, sprint: sprint1, type:, project:) }
  let!(:sprint1_wp4) { create(:work_package, sprint: sprint1, type:, project:) }
  let!(:sprint1_other_project_wp1) { create(:work_package, sprint: sprint1, type:, project: project2) }
  let!(:sprint1_other_project_wp2) { create(:work_package, sprint: sprint1, type:, project: project2) }
  let!(:sprint1_other_project_wp3) { create(:work_package, sprint: sprint1, type:, project: project2) }
  let!(:bucket) { create(:backlog_bucket, project:, name: "Backlog bucket") }
  let!(:bucket_wp1) { create(:work_package, backlog_bucket: bucket, position: 1, type:, project:) }
  let!(:bucket_wp2) { create(:work_package, backlog_bucket: bucket, position: 2, type:, project:) }

  let(:backlogs_page) { Pages::Backlog.new(project) }

  current_user do
    create(:user,
           member_with_roles: {
             project => manage_sprint_items_role,
             project2 => manage_sprint_items_role
           })
  end

  before do
    backlogs_page.visit!
  end

  context "in a non shared sprint" do
    it "displays work packages in correct order and allows dragging them around" do
      backlogs_page
        .expect_sprint_items_in_order(sprint1,
                                      items: [sprint1_wp1,
                                              sprint1_wp2,
                                              sprint1_wp3,
                                              sprint1_wp4])
      backlogs_page
        .drag_work_package(sprint1_wp1, before: sprint1_wp4)

      backlogs_page
        .expect_sprint_items_in_order(sprint1,
                                      items: [sprint1_wp2,
                                              sprint1_wp3,
                                              sprint1_wp1,
                                              sprint1_wp4])
      backlogs_page
        .drag_work_package(sprint1_wp1, before: sprint1_wp3)

      backlogs_page
        .expect_sprint_items_in_order(sprint1,
                                      items: [sprint1_wp2,
                                              sprint1_wp1,
                                              sprint1_wp3,
                                              sprint1_wp4])

      backlogs_page
        .drag_work_package(sprint1_wp1, into: sprint2)

      backlogs_page
        .expect_sprint_items_in_order(sprint1,
                                      items: [sprint1_wp2,
                                              sprint1_wp3,
                                              sprint1_wp4])
      backlogs_page
        .expect_sprint_items_in_order(sprint2, items: [sprint1_wp1])
    end

    context "when the sprint item was morphed by a Turbo update" do
      it "allows dragging the morphed item" do
        backlogs_page.click_in_sprint_story_move_menu(sprint1_wp2, "Move down")
        backlogs_page.expect_sprint_items_in_order(sprint1,
                                                   items: [sprint1_wp1,
                                                           sprint1_wp3,
                                                           sprint1_wp2,
                                                           sprint1_wp4])

        backlogs_page.drag_work_package(sprint1_wp2, before: sprint1_wp1)

        backlogs_page.expect_sprint_items_in_order(sprint1,
                                                   items: [sprint1_wp2,
                                                           sprint1_wp1,
                                                           sprint1_wp3,
                                                           sprint1_wp4])
      end
    end

    it "keeps drop indicators active after moving a bucket item into the sprint" do
      backlogs_page.drag_work_package(bucket_wp2, before: sprint1_wp4)
      backlogs_page.expect_sprint_items_in_order(
        sprint1,
        items: [sprint1_wp1, sprint1_wp2, sprint1_wp3, bucket_wp2, sprint1_wp4]
      )

      backlogs_page.drag_work_package(sprint1_wp1, before: sprint1_wp3)

      dnd_probe_state = page.evaluate_script(<<~JS)
        window.__opBacklogsDndProbeState
      JS
      drop_positions = dnd_probe_state.fetch("events").flat_map { |event| event.fetch("dropPositions") }

      expect(drop_positions)
        .to include({ "itemId" => sprint1_wp3.id.to_s, "position" => "top" }),
            JSON.pretty_generate(dnd_probe_state)
    end

    it "accepts a drop relative to a card that was itself dropped into the sprint" do
      # Regression: dropping a card into the sprint makes Turbo re-render it. The
      # re-rendered card has to stay a valid drop target so a second card can be
      # placed relative to it. Previously it was dropped from the drop targets, so
      # the second card fell to the list end instead of landing above the first.
      backlogs_page.drag_work_package(bucket_wp1, into: sprint2)
      backlogs_page.expect_sprint_items_in_order(sprint2, items: [bucket_wp1])

      backlogs_page.drag_work_package(bucket_wp2, before: bucket_wp1)

      backlogs_page.expect_sprint_items_in_order(sprint2, items: [bucket_wp2, bucket_wp1])
    end

    it "accepts a drop below a card that was itself dropped into the sprint" do
      # Same regression as above, but landing on the lower edge of the
      # re-rendered card, so the second card is placed after it.
      backlogs_page.drag_work_package(bucket_wp1, into: sprint2)
      backlogs_page.expect_sprint_items_in_order(sprint2, items: [bucket_wp1])

      backlogs_page.drag_work_package(bucket_wp2, after: bucket_wp1)

      backlogs_page.expect_sprint_items_in_order(sprint2, items: [bucket_wp1, bucket_wp2])
    end
  end

  # Regression AGILE-454: a link inside the lists navigated the backlogs frame
  # instead of the page, leaving its `src` pointing at the linked page. After
  # going back, the frame reload on the next move opened that page again.
  context "when leaving the backlogs page through a link and going back",
          with_flag: :sprint_reports do
    def drag_and_expect_to_stay_on_backlogs
      backlogs_page.drag_work_package(bucket_wp1, into: sprint2)

      backlogs_page.expect_sprint_items_in_order(sprint2, items: [bucket_wp1])
      expect(page).to have_current_path(backlogs_page.path)
    end

    it "stays on the backlogs page when the sprint report was opened" do
      backlogs_page.click_in_sprint_menu(sprint2, "Sprint report")
      expect(page).to have_heading("#{sprint2.name} report", level: 2)

      backlogs_page.go_back_to_backlogs
      drag_and_expect_to_stay_on_backlogs
    end

    it "stays on the backlogs page when a work package was opened from its ID link" do
      backlogs_page.work_package_card(sprint1_wp1).find(".op-wp-info-line--id a").click
      Pages::FullWorkPackage.new(sprint1_wp1).ensure_loaded

      backlogs_page.go_back_to_backlogs
      drag_and_expect_to_stay_on_backlogs
    end
  end

  context "when lacking the permission to manage sprint items" do
    current_user do
      create(:user,
             member_with_roles: {
               project => edit_role_without_manage_sprint_items
             })
    end

    it "displays work packages in correct order but does not allow dragging them around" do
      backlogs_page.expect_work_package_not_draggable(sprint1_wp1)
      backlogs_page.expect_work_package_not_draggable(sprint1_wp2)
      backlogs_page.expect_work_package_not_draggable(sprint1_wp3)
      backlogs_page.expect_work_package_not_draggable(sprint1_wp4)
    end
  end

  context "in a shared sprint" do
    let!(:project) do
      create(:project,
             types: [type],
             enabled_module_names: %w(work_package_tracking backlogs),
             sprint_sharing: "share_all_projects")
    end
    let!(:project2) { create(:project, sprint_sharing: "receive_shared") }
    let(:backlogs_page) { Pages::Backlog.new(project2) }

    it "displays work packages in correct order and allows dragging them around in a shared sprint" do
      backlogs_page
        .expect_sprint_items_in_order(sprint1,
                                      items: [sprint1_other_project_wp1,
                                              sprint1_other_project_wp2,
                                              sprint1_other_project_wp3])
      backlogs_page
        .drag_work_package(sprint1_other_project_wp1, before: sprint1_other_project_wp3)

      backlogs_page
        .expect_sprint_items_in_order(sprint1,
                                      items: [sprint1_other_project_wp2,
                                              sprint1_other_project_wp1,
                                              sprint1_other_project_wp3])
    end
  end
end
