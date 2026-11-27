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

require "rails_helper"

RSpec.describe Backlogs::SprintReports::Widgets::VelocityChart, type: :component do
  shared_let(:project) { create(:project) }
  shared_let(:user) { create(:user, member_with_permissions: { project => %i[view_sprints] }) }

  let(:previous_sprint) { build_stubbed(:sprint, project:, name: "Sprint 1") }
  let(:sprint) { build_stubbed(:sprint, :active, project:, name: "Sprint 2") }

  let(:velocity) do
    instance_double(Sprints::Velocity,
                    sprints: [previous_sprint, sprint],
                    preceding_sprints: [previous_sprint],
                    committed: [21.456, 13.0],
                    completed: [20.0, 8.6],
                    velocity: 8.6,
                    average: 14.31)
  end

  current_user { user }

  before { allow(Sprints::Velocity).to receive(:new).with(sprint, project).and_return(velocity) }

  subject(:rendered_component) { render_inline(described_class.new(sprint, project)) }

  def chart_data
    JSON.parse(rendered_component.at("opce-velocity-chart")["chart-data"])
  end

  it "renders the widget title" do
    expect(rendered_component).to have_text("Velocity chart")
  end

  it "passes the unit" do
    expect(chart_data["unit"]).to eq "story_points"
  end

  it "labels the bars with the sprint names" do
    expect(chart_data["labels"]).to eq ["Sprint 1", "Sprint 2"]
  end

  it "passes committed and completed story points rounded to whole numbers" do
    expect(chart_data["datasets"]).to eq [
      { "label" => "Committed", "data" => [21, 13] },
      { "label" => "Completed", "data" => [20, 9] }
    ]
  end

  it "passes the average rounded to one decimal" do
    expect(chart_data["average"]).to eq 14.3
  end

  it "passes the legend label of the average line" do
    expect(chart_data["averageLabel"]).to eq "Average"
  end

  it "passes the axis title" do
    expect(chart_data["yAxisTitle"]).to eq "Story points"
  end

  it "passes an accessible summary of the chart" do
    expect(chart_data["summary"])
      .to eq "Bar chart of committed and completed story points of the last 2 sprints. Average velocity: 14.3 SP."
  end

  it "passes the title of the sprint column for the accessible data table" do
    expect(chart_data["sprintColumnTitle"]).to eq "Sprint"
  end

  it "summarizes the velocity of the viewed sprint" do
    expect(rendered_component).to have_text("Sprint 2: 9 SP", normalize_ws: true)
  end

  it "summarizes the average with the number of preceding sprints" do
    expect(rendered_component).to have_text("Average of previous sprint: 14.3 SP", normalize_ws: true)
  end

  context "with a whole-numbered average" do
    let(:first_sprint) { build_stubbed(:sprint, project:, name: "Sprint 0") }
    let(:velocity) do
      instance_double(Sprints::Velocity,
                      sprints: [first_sprint, previous_sprint, sprint],
                      preceding_sprints: [first_sprint, previous_sprint],
                      committed: [10.0, 10.0, 10.0],
                      completed: [7.0, 9.0, 8.0],
                      velocity: 8.0,
                      average: 8.0)
    end

    it "omits the decimal" do
      expect(rendered_component).to have_text("Average of previous 2 sprints: 8 SP", normalize_ws: true)
    end
  end

  context "without preceding sprints" do
    let(:velocity) do
      instance_double(Sprints::Velocity,
                      sprints: [sprint],
                      preceding_sprints: [],
                      committed: [13.0],
                      completed: [8.6],
                      velocity: 8.6,
                      average: nil)
    end

    it "summarizes the velocity of the viewed sprint" do
      expect(rendered_component).to have_text("Sprint 2: 9 SP", normalize_ws: true)
    end

    it "does not summarize an average" do
      expect(rendered_component).to have_no_text("Average")
    end

    it "passes no average" do
      expect(chart_data["average"]).to be_nil
    end

    it "leaves the average out of the accessible summary" do
      expect(chart_data["summary"]).to eq "Bar chart of committed and completed story points of the last sprint."
    end
  end

  context "when the sprint was never started" do
    let(:sprint) { build_stubbed(:sprint, :in_planning, project:, start_date: nil, finish_date: nil) }

    it "renders nothing" do
      expect(rendered_component.to_s).to be_empty
    end
  end

  context "when the completed sprint has no dates" do
    let(:sprint) do
      build_stubbed(:sprint, :completed, project:, start_date: nil, finish_date: nil,
                                         started_at: 2.weeks.ago, completed_at: 1.day.ago)
    end

    it "renders nothing" do
      expect(rendered_component.to_s).to be_empty
    end
  end

  context "when the project allows multiple active sprints" do
    before { project.update!(allow_multiple_active_sprints: true) }

    it "renders nothing" do
      expect(rendered_component.to_s).to be_empty
    end
  end

  context "when the user lacks the view_sprints permission" do
    let(:user) { create(:user, member_with_permissions: { project => [] }) }

    it "renders nothing" do
      expect(rendered_component.to_s).to be_empty
    end
  end

  context "with the estimation unit feature active", with_flag: { project_settings_estimation_unit: true } do
    before { project.estimation_unit = estimation_unit }

    context "when estimation unit is story points" do
      let(:estimation_unit) { "story_points" }

      it "renders the widget" do
        expect(rendered_component).to have_element(:"opce-velocity-chart")
      end
    end

    context "when estimation unit is time" do
      let(:estimation_unit) { "time" }

      it "renders the widget" do
        expect(rendered_component).to have_element(:"opce-velocity-chart")
      end
    end

    context "when estimation unit is none" do
      let(:estimation_unit) { "none" }

      it "renders nothing" do
        expect(rendered_component.to_s).to be_empty
      end
    end
  end

  context "when estimation unit is time", with_flag: { project_settings_estimation_unit: true } do
    before { project.estimation_unit = "time" }

    it "passes the unit" do
      expect(chart_data["unit"]).to eq "time"
    end

    it "passes committed and completed hours rounded to two decimals" do
      expect(chart_data["datasets"]).to eq [
        { "label" => "Committed", "data" => [21.46, 13.0] },
        { "label" => "Completed", "data" => [20.0, 8.6] }
      ]
    end

    it "passes the average rounded to two decimals" do
      expect(chart_data["average"]).to eq 14.31
    end

    it "passes the axis title" do
      expect(chart_data["yAxisTitle"]).to eq "Estimated time"
    end

    it "passes an accessible summary of the chart" do
      expect(chart_data["summary"])
        .to eq "Bar chart of committed and completed estimated time of the last 2 sprints. Average velocity: 14.31h."
    end

    it "summarizes the velocity of the viewed sprint" do
      expect(rendered_component).to have_text("Sprint 2: 8.6h", normalize_ws: true)
    end

    it "summarizes the average with the number of preceding sprints" do
      expect(rendered_component).to have_text("Average of previous sprint: 14.31h", normalize_ws: true)
    end
  end
end
