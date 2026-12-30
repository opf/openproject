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

require "rails_helper"

RSpec.describe Backlogs::SprintComponent, type: :component do
  include Rails.application.routes.url_helpers

  shared_let(:type_feature) { create(:type_feature) }
  shared_let(:type_task) { create(:type_task) }
  shared_let(:default_status) { create(:default_status) }
  shared_let(:default_priority) { create(:default_priority) }
  shared_let(:user) { create(:admin) }
  current_user { user }

  let(:project) { create(:project, types: [type_feature, type_task]) }
  let(:sprint) do
    create(:sprint, project:, name: "Sprint 1",
                    start_date: Date.yesterday, finish_date: Date.tomorrow)
  end

  subject(:rendered_component) do
    render_inline(described_class.new(sprint:, project:, current_user: user))
  end

  def menu_items
    page.all(:role, :menuitem).map { it.text.squish }
  end

  describe "rendering" do
    context "with work packages" do
      let!(:work_package1) do
        create(:work_package, project:, type: type_feature, status: default_status,
                              priority: default_priority, story_points: 5, position: 1, sprint:)
      end
      let!(:work_package2) do
        create(:work_package, project:, type: type_feature, status: default_status,
                              priority: default_priority, story_points: 3, position: 2, sprint:)
      end

      it_behaves_like "rendering Box", row_count: 2, header: true, footer: false

      it "parks the empty-state prototype in a template for the dynamic controller" do
        expect(rendered_component)
          .to have_css("template[data-border-box-list-target='emptyStateTemplate']", visible: :all)
      end

      it "renders a Primer::Beta::BorderBox with the sprint id" do
        expect(rendered_component).to have_css(".Box#sprint_#{sprint.id}")
      end

      it "renders the sprint title in the header" do
        expect(rendered_component).to have_heading "Sprint 1", level: 4
        expect(rendered_component).to have_css("h4.f4", text: "Sprint 1")
      end

      it "renders the story points total in the header description" do
        expect(rendered_component).to have_text("8 points", normalize_ws: true)
      end

      it "keeps the story points total and its unit on one line" do
        expect(rendered_component.css(".velocity").text.strip).to eq("8 points")
      end

      context "when the project's estimation unit is time", with_flag: { project_settings_estimation_unit: true } do
        before do
          project.update!(estimation_unit: "time")
          work_package1.update!(estimated_hours: 5)
          work_package2.update!(estimated_hours: 3)
        end

        it "renders the estimated hours total instead of the story points total" do
          expect(rendered_component).to have_no_text("points")
          expect(rendered_component).to have_text(DurationConverter.output(8))
        end

        context "when the estimated hours total is zero" do
          before do
            work_package1.update!(estimated_hours: nil)
            work_package2.update!(estimated_hours: nil)
          end

          it "renders no velocity total" do
            expect(rendered_component).to have_no_css(".velocity")
          end
        end
      end

      context "when the project estimation unit is none", with_flag: { project_settings_estimation_unit: true } do
        before { project.update!(estimation_unit: "none") }

        it "renders no velocity total" do
          expect(rendered_component).to have_no_css(".velocity")
        end
      end

      it "renders the inferred work-package count in the header" do
        expect(rendered_component).to have_css(
          ".Counter",
          text: "2",
          aria: { label: I18n.t(:label_x_work_packages, count: 2), live: "polite" }
        )
      end

      it "renders story points on each work package card" do
        expect(rendered_component).to have_css("span", text: "5", aria: { hidden: true })
        expect(rendered_component).to have_css(".sr-only", text: "5 story points")
        expect(rendered_component).to have_css("span", text: "3", aria: { hidden: true })
        expect(rendered_component).to have_css(".sr-only", text: "3 story points")
      end

      it "renders one Box-row per work package" do
        expect(rendered_component).to have_text(work_package1.subject)
        expect(rendered_component).to have_text(work_package2.subject)
      end

      it "wires the list controller and value attributes for the sprint" do
        list_type = Backlogs::Target::SprintId.new(sprint.id).list_type

        expect(rendered_component).to have_css(".Box") do |box|
          expect(box["data-controller"]).to include("sortable-lists--list")
          expect(box["data-sortable-lists--list-type-value"]).to eq(list_type)
          expect(box["data-sortable-lists--list-id-value"]).to eq(sprint.id.to_s)
          expect(box["data-sortable-lists--list-accepted-type-value"]).to eq("work_package")
          expect(box["data-sortable-lists--list-drop-position-value"]).to eq("start")
        end
      end

      it "passes an explicit sprint test selector to the shared box" do
        expect(rendered_component).to have_css(".Box[data-test-selector='sprint-#{sprint.id}']")
      end

      it "wires draggable data on work package rows" do
        expect(rendered_component).to have_css(".Box-row#work_package_#{work_package1.id}") do |row|
          expect(row["data-controller"]).to eq("sortable-lists--item")
          expect(row["data-sortable-lists--item-id-value"]).to eq(work_package1.id.to_s)
          expect(row["data-sortable-lists--item-type-value"]).to eq("work_package")
          expect(row["draggable"]).to eq("true")
        end

        expect(rendered_component).to have_css(".Box-row#work_package_#{work_package1.id} .op-work-package-card") do |card|
          expect(card["data-controller"].split).to include("backlogs--work-package")
          expect(card["data-sortable-lists--item-target"]).to eq("preview handle focus")
          expect(card["data-backlogs--work-package-display-id-value"]).to eq(work_package1.display_id.to_s)
        end
      end

      it "renders the sprint kebab menu in the header" do
        expect(rendered_component).to have_element :"action-menu"
      end

      it "renders the add work package menu actions" do
        expect(rendered_component).to have_selector(:menuitem, "Add new work package") do |link|
          expect(link[:href]).to eq new_project_work_packages_dialog_path(project, sprint_id: sprint.id)
        end
        expect(rendered_component).to have_selector(:menuitem, "Add existing work package") do |link|
          expect(link[:href])
            .to eq add_existing_dialog_project_backlogs_work_packages_path(project, list_type: "sprint", list_id: sprint.id)
        end
      end
    end

    context "when the user lacks the manage_sprint_items permission" do
      let(:role) { create(:project_role, permissions: %i[view_sprints view_work_packages]) }
      let(:user) { create(:user, member_with_roles: { project => role }) }
      let!(:work_package1) do
        create(:work_package, project:, type: type_feature, status: default_status,
                              priority: default_priority, story_points: 5, position: 1, sprint:)
      end

      it "still renders the row as a sortable item, but fixed and not draggable" do
        expect(rendered_component).to have_css(".Box-row#work_package_#{work_package1.id}") do |row|
          expect(row["data-controller"]).to eq("sortable-lists--item")
          expect(row["data-sortable-lists--item-mobility-value"]).to eq("fixed")
        end
        expect(rendered_component).to have_no_css(".Box-row#work_package_#{work_package1.id}[draggable='true']")
        expect(rendered_component).to have_no_css(".op-work-package-card[data-sortable-lists--item-id-value]")
        expect(rendered_component).to have_no_css(".op-work-package-card[draggable='true']")
        expect(rendered_component).to have_no_css(".op-work-package-card.Box-card--draggable")
      end

      it "does not render the add work package menu actions" do
        expect(rendered_component).to have_no_selector(:menuitem, "Add new work package")
        expect(rendered_component).to have_no_selector(:menuitem, "Add existing work package")
      end
    end

    context "without work packages" do
      it_behaves_like "rendering Box", row_count: 0, header: true, footer: false
      it_behaves_like "rendering Blank Slate", heading: "Sprint 1 is empty"

      it "renders the empty-state blankslate" do
        expect(rendered_component).to have_text("Sprint 1 is empty")
      end
    end

    describe "sprint status label in header description" do
      context "when the sprint is in planning" do
        let(:sprint) do
          create(:sprint, :in_planning, project:, name: "Sprint 1",
                                        start_date: Date.tomorrow, finish_date: Date.tomorrow + 7)
        end

        it "renders the status label" do
          expect(rendered_component).to have_css(".Label", text: "In planning")
        end
      end

      context "when the sprint is active" do
        let(:sprint) do
          create(:sprint, :active, project:, name: "Sprint 1",
                                   start_date: Date.yesterday, finish_date: Date.tomorrow)
        end

        it "renders the status label" do
          expect(rendered_component).to have_css(".Label", text: "Active")
        end
      end

      context "when the sprint is completed" do
        let(:sprint) do
          create(:sprint, :completed, project:, name: "Sprint 1",
                                      start_date: 2.weeks.ago, finish_date: 1.week.ago)
        end

        it "renders the status label" do
          expect(rendered_component).to have_css(".Label", text: "Completed")
        end
      end

      context "when the sprint is team managed and the project has started it",
              with_flag: { team_managed_sprints: true } do
        let(:owner) do
          create(:project, types: [type_feature, type_task],
                           sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                           sprint_management: Projects::SprintSettings::TEAM_MANAGED)
        end
        let(:project) do
          create(:project, parent: owner, types: [type_feature, type_task],
                           sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED)
        end
        let(:sprint) do
          create(:sprint, :in_planning, project: owner, name: "Sprint 1",
                                        start_date: Date.yesterday, finish_date: Date.tomorrow)
        end

        before { create(:sprint_execution, sprint:, project:) }

        it "renders the project's status label" do
          expect(rendered_component).to have_css(".Label", text: "Active")
        end
      end
    end

    describe "edit menu visibility for shared sprints" do
      let(:source_project) { create(:project, sprint_sharing: "share_all_projects", types: [type_feature, type_task]) }
      let(:project) { create(:project, sprint_sharing: "receive_shared", types: [type_feature, type_task]) }
      let(:sprint) do
        create(:sprint, project: source_project, name: "Shared Sprint",
                        start_date: Date.yesterday, finish_date: Date.tomorrow)
      end

      context "when user has create_sprints only in the defining project" do
        let(:user) do
          create(:user,
                 member_with_roles: {
                   project => create(:project_role, permissions: %i[view_sprints view_work_packages]),
                   source_project => create(:project_role, permissions: %i[view_sprints create_sprints])
                 })
        end

        it "renders the edit sprint menu item" do
          expect(rendered_component).to have_text("Edit sprint")
        end
      end

      context "when user has create_sprints in neither project" do
        let(:user) do
          create(:user,
                 member_with_roles: {
                   project => create(:project_role, permissions: %i[view_sprints view_work_packages]),
                   source_project => create(:project_role, permissions: %i[view_sprints])
                 })
        end

        it "does not render the edit sprint menu item" do
          expect(rendered_component).to have_no_text("Edit sprint")
        end
      end
    end

    describe "sprint goal in header" do
      context "when the sprint has a goal for the project" do
        before do
          create(:sprint_goal, sprint:, project:, text: "Ship the reporting dashboard")
        end

        it "renders the goal text" do
          expect(rendered_component).to have_text("Ship the reporting dashboard")
        end

        it "describes the sprint heading with the goal text" do
          expect(rendered_component).to have_heading(
            "Sprint 1",
            level: 4,
            accessible_description: "Ship the reporting dashboard"
          )
        end
      end

      context "when the sprint has no goal for the project" do
        it "does not render goal text" do
          expect(rendered_component).to have_no_css("#sprint_#{sprint.id}_goal")
        end

        it "does not describe the sprint heading" do
          expect(rendered_component).to have_css("h4", text: "Sprint 1", aria: { describedby: nil })
        end
      end
    end

    describe "sprint actions in header" do
      context "when the sprint is in planning with date range set" do
        let(:sprint) do
          create(:sprint, :in_planning, project:, name: "Sprint 1",
                                        start_date: Date.tomorrow, finish_date: Date.tomorrow + 7)
        end

        it "renders the start-sprint link enabled" do
          expect(rendered_component).to have_link("Start sprint")
        end

        context "when params[:all] is true" do
          before do
            vc_test_controller.params[:all] = "1"
          end

          it "preserves ?all=true on the start-sprint link" do
            expect(rendered_component).to have_link(
              "Start sprint",
              href: start_project_backlogs_sprint_path(project, sprint, all: true)
            )
          end
        end
      end

      context "when the sprint is in planning without start date" do
        let(:sprint) do
          create(:sprint, :in_planning, project:, name: "Sprint 1",
                                        start_date: nil)
        end

        it "renders the start-sprint button as disabled" do
          expect(rendered_component).to have_selector(:link_or_button, "Start sprint", aria: { disabled: true })
        end
      end

      context "when the sprint is in planning with a finish date in the past" do
        let(:sprint) do
          create(:sprint, :in_planning, project:, name: "Sprint 1",
                                        start_date: 2.weeks.ago.to_date, finish_date: Date.yesterday)
        end

        it "renders the start-sprint button as disabled" do
          expect(rendered_component).to have_selector(:link_or_button, "Start sprint", aria: { disabled: true })
        end

        it "gives the past-finish-date reason" do
          expect(rendered_component).to have_element(
            "tool-tip",
            text: I18n.t("backlogs.sprint_component.start_sprint_disabled_reason_finish_date_in_past")
          )
        end
      end

      context "when the sprint is in planning and finishes today" do
        let(:sprint) do
          create(:sprint, :in_planning, project:, name: "Sprint 1",
                                        start_date: 2.weeks.ago.to_date, finish_date: Time.zone.today)
        end

        it "renders the start-sprint link enabled" do
          expect(rendered_component).to have_link("Start sprint")
        end
      end

      context "when the sprint is active" do
        let(:sprint) do
          create(:sprint, :active, project:, name: "Sprint 1",
                                   start_date: Date.yesterday, finish_date: Date.tomorrow)
        end
        let!(:task_board) { create(:board_grid_with_query, project:, linked: sprint) }

        it "renders the complete-sprint link" do
          expect(rendered_component).to have_link("Complete sprint")
        end

        context "when params[:all] is true" do
          before do
            vc_test_controller.params[:all] = "1"
          end

          it "preserves ?all=true on the complete-sprint link" do
            expect(rendered_component).to have_link(
              "Complete sprint",
              href: finish_project_backlogs_sprint_path(project, sprint, all: true)
            )
          end
        end

        it "preserves the grouped sprint action-menu structure" do
          rendered_component

          expect(menu_items).to eq(
            [
              "Edit sprint",
              "Add new work package",
              "Add existing work package",
              "Sprint board",
              "Burndown chart"
            ]
          )
          # The three item groups are separated by presentation-only dividers.
          expect(page).to have_css('li[role="presentation"]:nth-child(2)')
          expect(page).to have_css('li[role="presentation"]:nth-child(5)')
        end

        context "when the project estimation unit is none", with_flag: { project_settings_estimation_unit: true } do
          before { project.update!(estimation_unit: "none") }

          it "hides the burndown chart menu item, since there is nothing to burn down" do
            rendered_component

            expect(menu_items).not_to include("Burndown chart")
          end
        end
      end

      context "with sprint_reports feature flag active", with_flag: :sprint_reports do
        it "shows sprint report in the action menu instead of burndown chart" do
          rendered_component

          expect(menu_items).to eq(
            [
              "Edit sprint",
              "Add new work package",
              "Add existing work package",
              "Sprint report"
            ]
          )
        end

        context "when the user lacks view_sprints permission" do
          let(:role) { create(:project_role, permissions: %i[view_work_packages create_sprints]) }
          let(:user) { create(:user, member_with_roles: { project => role }) }

          it "hides both the sprint report and burndown chart menu items" do
            rendered_component

            expect(menu_items).not_to include("Sprint report")
            expect(menu_items).not_to include("Burndown chart")
          end
        end
      end

      context "when another active sprint blocks starting this one" do
        let(:sprint) do
          create(:sprint, :in_planning, project: sprint_owner, name: "Sprint 1",
                                        start_date: Date.tomorrow, finish_date: Date.tomorrow + 7)
        end

        context "when the sprint is native to the project" do
          let(:sprint_owner) { project }

          context "with another active sprint in the same project" do
            let!(:active_sprint) do
              create(:sprint, :active, project:,
                                       start_date: Date.yesterday, finish_date: Date.tomorrow)
            end

            it "disables the start-sprint button" do
              expect(rendered_component).to have_selector(:link_or_button, "Start sprint", aria: { disabled: true })
            end

            it "gives the generic active-sprint reason" do
              expect(rendered_component).to have_element(
                "tool-tip",
                text: I18n.t("backlogs.sprint_component.start_sprint_disabled_reason_active_sprint")
              )
            end
          end

          context "without another active sprint" do
            it "renders the start-sprint link enabled" do
              expect(rendered_component).to have_link("Start sprint")
            end
          end
        end

        context "when the sprint is shared into the project via a work package (leftover), without sprint sharing enabled" do
          let(:project) { create(:project, sprint_sharing: "no_sharing", types: [type_feature, type_task]) }
          let(:sprint_owner) { create(:project, sprint_sharing: "no_sharing", types: [type_feature, type_task]) }
          let!(:work_package) do
            create(:work_package, project:, type: type_feature, status: default_status,
                                  priority: default_priority, sprint:)
          end

          context "when the owning project has another active sprint not shared with this project" do
            let!(:invisible_active_sprint) do
              create(:sprint, :active, project: sprint_owner,
                                       start_date: Date.yesterday, finish_date: Date.tomorrow)
            end

            it "disables the start-sprint button" do
              expect(rendered_component).to have_selector(:link_or_button, "Start sprint", aria: { disabled: true })
            end

            it "gives the shared-sprint reason" do
              expect(rendered_component).to have_element(
                "tool-tip",
                text: I18n.t("backlogs.sprint_component.start_sprint_disabled_reason_shared_sprint")
              )
            end

            context "and this project also has its own active sprint" do
              let!(:own_active_sprint) do
                create(:sprint, :active, project:,
                                         start_date: Date.yesterday, finish_date: Date.tomorrow)
              end

              it "disables the start-sprint button" do
                expect(rendered_component).to have_selector(:link_or_button, "Start sprint", aria: { disabled: true })
              end

              it "gives the generic active-sprint reason instead, since this project can't start anything either way" do
                expect(rendered_component).to have_element(
                  "tool-tip",
                  text: I18n.t("backlogs.sprint_component.start_sprint_disabled_reason_active_sprint")
                )
              end
            end
          end

          context "when the owning project allows multiple active sprints" do
            let(:sprint_owner) do
              create(:project, sprint_sharing: "no_sharing", allow_multiple_active_sprints: true,
                               types: [type_feature, type_task])
            end
            let!(:invisible_active_sprint) do
              create(:sprint, :active, project: sprint_owner,
                                       start_date: Date.yesterday, finish_date: Date.tomorrow)
            end

            it "renders the start-sprint link enabled" do
              expect(rendered_component).to have_link("Start sprint")
            end
          end

          context "when the owning project has no other active sprint" do
            it "renders the start-sprint link enabled" do
              expect(rendered_component).to have_link("Start sprint")
            end
          end
        end

        context "when a shared sprint that is visible on this project is active" do
          let(:project) { create(:project, sprint_sharing: "no_sharing", types: [type_feature, type_task]) }
          let(:sprint_owner) { create(:project, sprint_sharing: "no_sharing", types: [type_feature, type_task]) }
          let!(:active_shared_sprint) do
            create(:sprint, :active, project: sprint_owner,
                                     start_date: Date.yesterday, finish_date: Date.tomorrow)
          end
          let!(:work_package_for_active_shared_sprint) do
            create(:work_package, project:, type: type_feature, status: default_status,
                                  priority: default_priority, sprint: active_shared_sprint)
          end

          context "when rendering this project's own sprint" do
            let(:sprint) do
              create(:sprint, :in_planning, project:, name: "Own Sprint",
                                            start_date: Date.tomorrow, finish_date: Date.tomorrow + 7)
            end

            it "disables the start-sprint button" do
              expect(rendered_component).to have_selector(:link_or_button, "Start sprint", aria: { disabled: true })
            end

            it "gives the generic active-sprint reason" do
              expect(rendered_component).to have_element(
                "tool-tip",
                text: I18n.t("backlogs.sprint_component.start_sprint_disabled_reason_active_sprint")
              )
            end
          end

          context "when rendering another leftover sprint from the same owning project" do
            let(:sprint) do
              create(:sprint, :in_planning, project: sprint_owner, name: "Second Leftover Sprint",
                                            start_date: Date.tomorrow, finish_date: Date.tomorrow + 7)
            end
            let!(:work_package) do
              create(:work_package, project:, type: type_feature, status: default_status,
                                    priority: default_priority, sprint:)
            end

            it "disables the start-sprint button" do
              expect(rendered_component).to have_selector(:link_or_button, "Start sprint", aria: { disabled: true })
            end

            it "gives the generic active-sprint reason, since the blocking sprint is visible on this board" do
              expect(rendered_component).to have_element(
                "tool-tip",
                text: I18n.t("backlogs.sprint_component.start_sprint_disabled_reason_active_sprint")
              )
            end
          end
        end
      end

      context "when the project is set to receive shared sprints" do
        let(:parent) { create(:project, sprint_sharing: "share_subprojects", types: [type_feature, type_task]) }
        let(:project) { create(:project, parent:, sprint_sharing: "receive_shared", types: [type_feature, type_task]) }
        let(:sprint) do
          create(:sprint, :in_planning, project:, name: "Sprint 1",
                                        start_date: Date.tomorrow, finish_date: Date.tomorrow + 7)
        end

        # This testcase is reproducible on the UI, only if the owned sprint has work packages associated to it.
        # Otherwise it won't show up when the project sprint sharing mode is set to receive sprints.
        it "disables the start-sprint button for own sprints" do
          expect(rendered_component).to have_selector(:link_or_button, "Start sprint", aria: { disabled: true })
        end

        it "gives the receiving-shared-sprints reason" do
          expect(rendered_component).to have_element(
            "tool-tip",
            text: I18n.t("backlogs.sprint_component.start_sprint_disabled_reason_receiving_shared_sprints")
          )
        end

        context "when the project allows multiple active sprints" do
          before { project.update!(allow_multiple_active_sprints: true) }

          it "still disables the start-sprint button for own sprints" do
            expect(rendered_component).to have_selector(:link_or_button, "Start sprint", aria: { disabled: true })
          end
        end

        context "when the sprint is received from the sharer" do
          let(:sprint) do
            create(:sprint, :in_planning, project: parent, name: "Shared Sprint",
                                          start_date: Date.tomorrow, finish_date: Date.tomorrow + 7)
          end

          it "renders the start-sprint link enabled" do
            expect(rendered_component).to have_link("Start sprint")
          end
        end
      end

      context "when the sprints are team managed", with_flag: { team_managed_sprints: true } do
        let(:owner) do
          create(:project, types: [type_feature, type_task],
                           sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                           sprint_management: Projects::SprintSettings::TEAM_MANAGED)
        end
        let(:project) do
          create(:project, parent: owner, types: [type_feature, type_task],
                           sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED)
        end
        let(:sprint_status) { :in_planning }
        let(:sprint) do
          create(:sprint, sprint_status, project: owner, name: "Sprint 1",
                                         start_date: Date.tomorrow, finish_date: Date.tomorrow + 7)
        end

        it "renders the start-sprint link enabled" do
          expect(rendered_component).to have_link("Start sprint")
        end

        context "when the user may start sprints only in the owning project" do
          let(:user) do
            create(:user, member_with_permissions: { owner => %i[view_sprints start_complete_sprint show_board_views] })
          end

          it "does not render the start-sprint action" do
            expect(rendered_component).to have_text("Sprint 1")
            expect(rendered_component).to have_no_selector(:link_or_button, "Start sprint")
          end
        end

        context "when another project started the sprint" do
          before { create(:sprint_execution, sprint:, project: owner) }

          it "renders the start-sprint link enabled" do
            expect(rendered_component).to have_link("Start sprint")
          end

          it "does not render the burndown chart menu item" do
            rendered_component

            expect(menu_items).not_to include("Burndown chart")
          end

          it "does not render the complete-sprint action" do
            expect(rendered_component).to have_no_selector(:link_or_button, "Complete sprint")
          end
        end

        context "when the sprint is active centrally" do
          let(:sprint_status) { :active }

          it "renders the start-sprint link enabled and no complete-sprint action", :aggregate_failures do
            expect(rendered_component).to have_link("Start sprint")
            expect(rendered_component).to have_no_selector(:link_or_button, "Complete sprint")
          end
        end

        context "when the project started the sprint" do
          before { create(:sprint_execution, sprint:, project:) }

          it "renders the complete-sprint action but not the start-sprint action", :aggregate_failures do
            expect(rendered_component).to have_link("Complete sprint")
            expect(rendered_component).to have_no_selector(:link_or_button, "Start sprint")
          end

          context "when the user may complete sprints only in the owning project" do
            let(:user) do
              create(:user, member_with_permissions: { owner => %i[view_sprints start_complete_sprint show_board_views] })
            end

            it "does not render the complete-sprint action" do
              expect(rendered_component).to have_text("Sprint 1")
              expect(rendered_component).to have_no_selector(:link_or_button, "Complete sprint")
            end
          end

          it "renders the burndown chart menu item" do
            rendered_component

            expect(menu_items).to include("Burndown chart")
          end
        end

        context "when the project runs another sprint of the owner" do
          before { create(:sprint_execution, sprint: create(:sprint, project: owner), project:) }

          it "disables the start-sprint button" do
            expect(rendered_component).to have_selector(:link_or_button, "Start sprint", aria: { disabled: true })
          end

          it "gives the active-sprint reason" do
            expect(rendered_component).to have_element(
              "tool-tip",
              text: I18n.t("backlogs.sprint_component.start_sprint_disabled_reason_active_sprint")
            )
          end
        end

        context "when another project runs another sprint of the owner" do
          before { create(:sprint_execution, sprint: create(:sprint, project: owner), project: owner) }

          it "renders the start-sprint link enabled" do
            expect(rendered_component).to have_link("Start sprint")
          end
        end

        context "when the project no longer receives the sprint" do
          let(:project) { create(:project, types: [type_feature, type_task]) }

          it "does not render the start-sprint action" do
            expect(rendered_component).to have_text("Sprint 1")
            expect(rendered_component).to have_no_selector(:link_or_button, "Start sprint")
          end

          context "when the project started the sprint before" do
            before { create(:sprint_execution, sprint:, project:) }

            it "renders the complete-sprint action" do
              expect(rendered_component).to have_link("Complete sprint")
            end
          end
        end
      end
    end
  end

  describe "dates" do
    let(:start_date) { Date.new(2025, 1, 15) }
    let(:finish_date) { Date.new(2025, 1, 29) }
    let(:started_at) { Time.utc(2025, 1, 16, 9, 30) }
    let(:completed_at) { Time.utc(2025, 1, 30, 17, 45) }

    context "when the sprint is in planning" do
      let(:sprint) { create(:sprint, :in_planning, project:, start_date:, finish_date:) }

      it "shows the planned dates without marking them" do
        expect(rendered_component).to have_element(:time, datetime: "2025-01-15")
        expect(rendered_component).to have_element(:time, datetime: "2025-01-29")
        expect(rendered_component).to have_no_text("(planned)")
      end

      context "without dates" do
        let(:start_date) { nil }
        let(:finish_date) { nil }

        it "shows no dates" do
          expect(rendered_component).to have_no_element(:time)
        end
      end
    end

    context "when the sprint is active" do
      let(:sprint) { create(:sprint, :active, project:, start_date:, finish_date:, started_at:) }

      it "shows the actual start with its timestamp as title and the planned finish" do
        expect(rendered_component).to have_element(:time, datetime: "2025-01-16T09:30:00Z", title: true)
        expect(rendered_component).to have_element(:time, datetime: "2025-01-29")
        expect(rendered_component).to have_no_element(:time, datetime: "2025-01-15")
      end
    end

    context "when the sprint is completed" do
      let(:sprint) do
        create(:sprint, :completed, project:, start_date:, finish_date:, started_at:, completed_at:)
      end

      it "shows the actual start and finish with their timestamps as titles" do
        expect(rendered_component).to have_element(:time, datetime: "2025-01-16T09:30:00Z", title: true)
        expect(rendered_component).to have_element(:time, datetime: "2025-01-30T17:45:00Z", title: true)
      end

      context "without planned dates" do
        let(:start_date) { nil }
        let(:finish_date) { nil }

        it "still shows the actual start and finish" do
          expect(rendered_component).to have_element(:time, datetime: "2025-01-16T09:30:00Z")
          expect(rendered_component).to have_element(:time, datetime: "2025-01-30T17:45:00Z")
        end
      end
    end

    context "when the sprint is team managed and the project has started it",
            with_flag: { team_managed_sprints: true } do
      let(:owner) do
        create(:project, types: [type_feature, type_task],
                         sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                         sprint_management: Projects::SprintSettings::TEAM_MANAGED)
      end
      let(:project) do
        create(:project, parent: owner, types: [type_feature, type_task],
                         sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED)
      end
      let(:sprint) { create(:sprint, :in_planning, project: owner, start_date:, finish_date:) }

      before { create(:sprint_execution, sprint:, project:, started_at:) }

      it "shows the project's actual start and the planned finish" do
        expect(rendered_component).to have_element(:time, datetime: "2025-01-16T09:30:00Z", title: true)
        expect(rendered_component).to have_element(:time, datetime: "2025-01-29")
        expect(rendered_component).to have_no_element(:time, datetime: "2025-01-15")
      end
    end
  end
end
