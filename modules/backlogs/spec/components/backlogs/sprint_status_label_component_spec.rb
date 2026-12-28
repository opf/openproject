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

RSpec.describe Backlogs::SprintStatusLabelComponent, type: :component do
  subject(:rendered_component) { render_inline(described_class.new(sprint:, project:)) }

  let(:project) { sprint.project }

  context "when the sprint is in planning" do
    let(:sprint) { build_stubbed(:sprint, :in_planning) }

    it "renders the in planning label" do
      expect(rendered_component).to have_css(".Label", text: "In planning")
    end
  end

  context "when the sprint is active" do
    let(:sprint) { build_stubbed(:sprint, :active) }

    it "renders the active label" do
      expect(rendered_component).to have_css(".Label", text: "Active")
    end
  end

  context "when the sprint is completed" do
    let(:sprint) { build_stubbed(:sprint, :completed) }

    it "renders the completed label" do
      expect(rendered_component).to have_css(".Label", text: "Completed")
    end
  end

  context "when the sprint is team managed", with_flag: { team_managed_sprints: true } do
    let(:owner) do
      create(:project, sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                       sprint_management: Projects::SprintSettings::TEAM_MANAGED)
    end
    let(:project) { create(:project, parent: owner, sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED) }
    let(:sprint) { create(:sprint, :in_planning, project: owner) }

    context "when another project has started it" do
      before { create(:sprint_execution, sprint:, project: owner) }

      it "renders the project's status" do
        expect(rendered_component).to have_css(".Label", text: "In planning")
      end
    end

    context "when the project has started it" do
      before { create(:sprint_execution, sprint:, project:) }

      it "renders the project's status" do
        expect(rendered_component).to have_css(".Label", text: "Active")
      end
    end

    context "when the project has completed it" do
      before { create(:sprint_execution, :completed, sprint:, project:) }

      it "renders the project's status" do
        expect(rendered_component).to have_css(".Label", text: "Completed")
      end
    end
  end
end
