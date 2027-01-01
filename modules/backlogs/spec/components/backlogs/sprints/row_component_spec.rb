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

RSpec.describe Backlogs::Sprints::RowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:project) { build_stubbed(:project) }
  let(:user) { build_stubbed(:user) }
  let(:columns) { %i[name status start_date finish_date work_package_count] }
  let(:work_package_counts) { {} }
  let(:table) do
    instance_double(
      Backlogs::Sprints::TableComponent,
      columns:,
      grid_class: "test",
      has_actions?: true,
      mobile_columns: %i[name status],
      mobile_labels: [],
      project:,
      work_package_counts:
    )
  end

  subject(:rendered_component) do
    render_inline(described_class.new(row: sprint, table:))
  end

  before do
    login_as(user)
    allow(table).to receive(:main_column?).and_return(false)
  end

  describe "name link" do
    context "when sprint is in planning" do
      let(:sprint) { build_stubbed(:sprint, :in_planning, project:, name: "Planning sprint") }

      it "links to the backlog filtered by sprint" do
        expect(rendered_component).to have_link(
          "Planning sprint",
          href: project_backlogs_backlog_path(project, sprint_ids: [sprint.id.to_s].to_json)
        )
      end
    end

    context "when sprint is active" do
      let(:sprint) { build_stubbed(:sprint, :active, project:, name: "Active sprint") }

      context "and a board exists" do
        let(:board) { build_stubbed(:board_grid, project:, linked: sprint) }

        before do
          allow(sprint).to receive(:task_board_for).with(project).and_return(board)
        end

        it "links to the sprint task board" do
          expect(rendered_component).to have_link("Active sprint", href: project_backlogs_sprint_taskboard_path(project, sprint))
        end
      end

      context "and the board is missing" do
        before do
          allow(sprint).to receive(:task_board_for).with(project).and_return(nil)
        end

        it "renders the sprint name as text instead of a link" do
          expect(rendered_component).to have_no_link("Active sprint")
        end
      end
    end

    context "when sprint is completed", with_settings: { work_package_list_default_columns: %i[id subject] } do
      let(:sprint) { build_stubbed(:sprint, :completed, project:, name: "Completed sprint", id: 123) }

      it "links to work packages filtered by sprint" do
        query_props = {
          f: [{ n: "sprintId", o: "=", v: ["123"] }],
          t: "position:asc",
          c: %w[id subject sprint story_points],
          is: false
        }.to_json

        expect(rendered_component).to have_link(
          "Completed sprint",
          href: project_work_packages_path(project, query_props:)
        )
      end
    end
  end

  describe "action menu" do
    let(:sprint) { build_stubbed(:sprint, :in_planning, project:, name: "Sprint 42") }

    before do
      allow(user).to receive(:allowed_in_project?).and_return(false)
      allow(sprint).to receive(:task_board_for).and_return(nil)
    end

    describe "edit sprint" do
      context "when the user has create_sprints permission" do
        before { allow(user).to receive(:allowed_in_project?).with(:create_sprints, project).and_return(true) }

        it "shows the edit action" do
          expect(rendered_component).to have_selector(:menuitem, text: "Edit sprint")
        end
      end

      context "when the user lacks create_sprints permission" do
        it "hides the edit action" do
          expect(rendered_component).to have_no_selector(:menuitem, text: "Edit sprint")
        end
      end
    end

    describe "sprint board" do
      context "when a task board exists" do
        before { allow(sprint).to receive(:task_board_for).with(project).and_return(build_stubbed(:board_grid)) }

        it "shows the sprint board action" do
          expect(rendered_component).to have_selector(:menuitem, text: "Sprint board")
        end
      end

      context "when no task board exists" do
        it "hides the sprint board action" do
          expect(rendered_component).to have_no_selector(:menuitem, text: "Sprint board")
        end
      end
    end

    context "when no actions are available to the user" do
      it "does not render the more button" do
        expect(rendered_component).to have_no_test_selector("sprints--more")
      end
    end

    describe "sprint report" do
      before { allow(user).to receive(:allowed_in_project?).with(:view_sprints, project).and_return(true) }

      context "when the sprint_reports feature flag is active", with_flag: :sprint_reports do
        it "shows the sprint report action linking to the report page" do
          expect(rendered_component).to have_selector(
            :menuitem,
            text: "Sprint report"
          )
        end

        it "renders the more button" do
          expect(rendered_component).to have_test_selector("sprints--more")
        end
      end

      context "when the sprint_reports feature flag is inactive" do
        it "hides the sprint report action" do
          expect(rendered_component).to have_no_selector(
            :menuitem,
            text: "Sprint report"
          )
        end
      end

      context "when the user lacks view_sprints permission", with_flag: :sprint_reports do
        before { allow(user).to receive(:allowed_in_project?).with(:view_sprints, project).and_return(false) }

        it "hides the sprint report action" do
          expect(rendered_component).to have_no_selector(
            :menuitem,
            text: "Sprint report"
          )
        end
      end
    end
  end

  describe "additional row behavior" do
    let(:sprint) do
      build_stubbed(:sprint, :in_planning,
                    project:,
                    name: "Sprint 42",
                    start_date: Date.new(2025, 9, 1),
                    finish_date: Date.new(2025, 9, 15))
    end

    context "with a mapped work package count" do
      let(:work_package_counts) { { sprint.id => 7 } }

      it "shows dates, status and mapped work package count" do
        expect(rendered_component).to have_css(".start_date", text: "09/01/2025")
        expect(rendered_component).to have_css(".finish_date", text: "09/15/2025")
        expect(rendered_component).to have_css(".status", text: "In planning")
        expect(rendered_component).to have_css(".work_package_count", text: "7")
      end
    end

    context "without a mapped work package count" do
      let(:work_package_counts) { {} }

      it "falls back to zero" do
        expect(rendered_component).to have_css(".work_package_count", text: "0")
      end
    end
  end

  describe "dates" do
    let(:start_date) { Date.new(2025, 1, 15) }
    let(:finish_date) { Date.new(2025, 1, 29) }
    let(:started_at) { Time.utc(2025, 1, 16, 9, 30) }
    let(:completed_at) { Time.utc(2025, 1, 30, 17, 45) }

    context "when the sprint is in planning" do
      let(:sprint) { build_stubbed(:sprint, :in_planning, project:, start_date:, finish_date:) }

      it "shows both planned dates and marks them as planned" do
        expect(rendered_component).to have_element(:time, datetime: "2025-01-15")
        expect(rendered_component).to have_css(".start_date", text: "(planned)")
        expect(rendered_component).to have_element(:time, datetime: "2025-01-29")
        expect(rendered_component).to have_css(".finish_date", text: "(planned)")
      end

      context "without a finish date" do
        let(:finish_date) { nil }

        it "leaves the finish date empty" do
          expect(rendered_component).to have_css(".start_date", text: "(planned)")
          expect(rendered_component).to have_element(:time, count: 1)
          expect(rendered_component).to have_no_css(".finish_date", text: "(planned)")
        end
      end
    end

    context "when the sprint is active" do
      let(:sprint) { build_stubbed(:sprint, :active, project:, start_date:, finish_date:, started_at:) }

      it "shows the actual start with its timestamp as title and the planned finish" do
        expect(rendered_component).to have_element(:time, datetime: "2025-01-16T09:30:00Z", title: true)
        expect(rendered_component).to have_no_css(".start_date", text: "(planned)")
        expect(rendered_component).to have_element(:time, datetime: "2025-01-29")
        expect(rendered_component).to have_css(".finish_date", text: "(planned)")
      end
    end

    context "when the sprint is completed" do
      let(:sprint) do
        build_stubbed(:sprint, :completed, project:, start_date:, finish_date:, started_at:, completed_at:)
      end

      it "shows the actual start and finish" do
        expect(rendered_component).to have_element(:time, datetime: "2025-01-16T09:30:00Z", title: true)
        expect(rendered_component).to have_element(:time, datetime: "2025-01-30T17:45:00Z", title: true)
        expect(rendered_component).to have_no_text("(planned)")
      end
    end
  end

  context "when the sprint is team managed and the project has started it",
          with_flag: { team_managed_sprints: true } do
    let(:owner) do
      create(:project, sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                       sprint_management: Projects::SprintSettings::TEAM_MANAGED)
    end
    let(:project) { create(:project, parent: owner, sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED) }
    let(:sprint) do
      create(:sprint, :in_planning, project: owner, start_date: Date.new(2025, 1, 15), finish_date: Date.new(2025, 1, 29))
    end

    before { create(:sprint_execution, sprint:, project:, started_at: Time.utc(2025, 1, 16, 9, 30)) }

    it "shows the project's status" do
      expect(rendered_component).to have_css(".status", text: "Active")
    end

    it "links to the project's sprint task board" do
      allow(sprint).to receive(:task_board_for).with(project).and_return(build_stubbed(:board_grid, project:, linked: sprint))

      expect(rendered_component).to have_link(sprint.name, href: project_backlogs_sprint_taskboard_path(project, sprint))
    end

    it "shows the project's actual start and the planned finish" do
      expect(rendered_component).to have_element(:time, datetime: "2025-01-16T09:30:00Z", title: true)
      expect(rendered_component).to have_css(".finish_date", text: "(planned)")
      expect(rendered_component).to have_no_css(".start_date", text: "(planned)")
    end
  end

  context "when the sprint is team managed and only another project has started it",
          with_flag: { team_managed_sprints: true } do
    let(:owner) do
      create(:project, sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                       sprint_management: Projects::SprintSettings::TEAM_MANAGED)
    end
    let(:project) { create(:project, parent: owner, sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED) }
    let(:sprint) { create(:sprint, :in_planning, project: owner) }

    before { create(:sprint_execution, sprint:, project: owner) }

    it "links to the backlog filtered by sprint" do
      expect(rendered_component).to have_link(
        sprint.name,
        href: project_backlogs_backlog_path(project, sprint_ids: [sprint.id.to_s].to_json)
      )
    end
  end
end
