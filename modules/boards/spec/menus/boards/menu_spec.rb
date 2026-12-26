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

RSpec.describe Boards::Menu do
  let(:project) { create(:project) }
  let(:instance) { described_class.new(project:, params: {}) }

  describe "order" do
    before do
      [
        "Board 10",
        "Board 2",
        "Board 1"
      ].each do |name|
        create(:board_grid, project:, name:)
      end
    end

    it "orders boards by name with numbers naturally" do
      expect(instance.global_queries)
        .to match(["Board 1", "Board 2", "Board 10"].map { have_attributes(title: it) })
    end
  end

  describe "#active_sprint_queries" do
    let(:user) { create(:user, member_with_permissions: { project => permissions }) }
    let(:permissions) { %i[view_sprints view_work_packages show_board_views] }
    let(:params) { {} }
    let(:instance) { described_class.new(project:, params:) }

    current_user { user }

    context "with the server_sprint_board feature flag", with_flag: :server_sprint_board do
      it "groups the active sprint board link under the Active header" do
        expect(instance.active_sprint_queries).to contain_exactly(
          have_attributes(
            header: "Active",
            children: contain_exactly(
              have_attributes(title: "Active sprint",
                              href: "/projects/#{project.identifier}/boards/active_sprint",
                              selected: false)
            )
          )
        )
      end

      it "renders the group first in the menu" do
        expect(instance.menu_items.first).to have_attributes(header: "Active")
      end

      context "when on the active sprint board" do
        let(:params) { { active_sprint: "true" } }

        it "marks the item as selected" do
          expect(instance.active_sprint_queries.first.children).to contain_exactly(have_attributes(selected: true))
        end
      end

      context "with an active sprint" do
        let!(:sprint) { create(:sprint, :active, project:, name: "Sprint 5") }

        it "names the sprint in the item" do
          expect(instance.active_sprint_queries.first.children).to contain_exactly(
            have_attributes(title: "Active sprint: Sprint 5",
                            href: "/projects/#{project.identifier}/boards/active_sprint")
          )
        end
      end

      context "when the project allows multiple active sprints" do
        let(:project) { create(:project, allow_multiple_active_sprints: true) }
        let!(:sprint5) { create(:sprint, :active, project:, name: "Sprint 5", start_date: 2.days.ago) }
        let!(:sprint6) { create(:sprint, :active, project:, name: "Sprint 6", start_date: 1.day.ago) }
        let(:params) { { sprint_id: sprint6.id.to_s } }

        it "lists every active sprint with its own board" do
          expect(instance.active_sprint_queries.first.children).to contain_exactly(
            have_attributes(title: "Active sprint: Sprint 5",
                            href: "/projects/#{project.identifier}/boards/active_sprints/#{sprint5.id}",
                            selected: false),
            have_attributes(title: "Active sprint: Sprint 6",
                            href: "/projects/#{project.identifier}/boards/active_sprints/#{sprint6.id}",
                            selected: true)
          )
        end
      end

      context "without the view_sprints permission" do
        let(:permissions) { %i[view_work_packages show_board_views] }

        it "is empty" do
          expect(instance.active_sprint_queries).to be_empty
        end
      end

      context "when backlogs is disabled" do
        let(:project) { create(:project, enabled_module_names: %i[work_package_tracking board_view]) }

        it "is empty" do
          expect(instance.active_sprint_queries).to be_empty
        end
      end
    end

    context "without the server_sprint_board feature flag" do
      it "is empty" do
        expect(instance.active_sprint_queries).to be_empty
      end
    end
  end
end
