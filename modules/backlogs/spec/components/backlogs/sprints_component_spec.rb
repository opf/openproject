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

RSpec.describe Backlogs::SprintsComponent, type: :component do
  shared_let(:sprints) { [] }
  shared_let(:active_sprints) { [] }

  let(:permissions) { %i[create_sprints] }
  let(:project) { create(:project) }
  let(:user) { create(:user, member_with_permissions: { project => permissions }) }

  current_user { user }

  def render_component
    render_inline(
      described_class.new(
        sprints:,
        work_packages_by_sprint_id: WorkPackage.all.group_by(&:sprint_id),
        active_sprints:,
        project:,
        current_user:
      )
    )
  end

  before { render_component }

  it "renders the sprints heading" do
    expect(page).to have_css("h3", text: "Sprints")
    expect(page).to have_no_css(".Counter")
  end

  describe "new sprint button" do
    context "when the user can create sprints and the project does not receive shared sprints" do
      let(:project) { create(:project, sprint_sharing: "no_sharing") }

      it "renders the new sprint button" do
        expect(page).to have_css("[data-test-selector='op-sprints--new-sprint-button']")
      end
    end

    context "when the project receives shared sprints" do
      let(:project) { create(:project, sprint_sharing: "receive_shared") }

      it "does not render the new sprint button" do
        expect(page).to have_no_css("[data-test-selector='op-sprints--new-sprint-button']")
      end
    end

    context "when the user lacks create_sprints permission" do
      let(:permissions) { %i[view_sprints] }

      it "does not render the new sprint button" do
        expect(page).to have_no_css("[data-test-selector='op-sprints--new-sprint-button']")
      end
    end
  end

  describe "with no sprints" do
    it "renders the blankslate title" do
      expect(page).to have_text("No sprints present yet")
    end

    context "when the user can manage sprint sharing" do
      context "when the project receives shared sprints" do
        let(:permissions) { %i[share_sprint] }
        let(:project) { create(:project, sprint_sharing: "receive_shared") }

        it "shows the receive_and_manage description with a settings link" do
          expect(page).to have_text(/This project receives sprints/)
          expect(page).to have_link("project settings")
        end
      end

      context "when the user can create sprints and the project does not receive shared sprints" do
        let(:permissions) { %i[share_sprint create_sprints] }

        it "shows the create_and_manage description with a settings link" do
          expect(page).to have_text(/To start planning your sprint, create one here/)
          expect(page).to have_link("project settings")
        end
      end

      context "when the user cannot create sprints" do
        let(:permissions) { %i[share_sprint] }

        it "shows the manage description with a settings link" do
          expect(page).to have_text(/To start planning your sprint, go to the/)
          expect(page).to have_link("project settings")
        end
      end
    end

    context "when the user cannot manage sprint sharing" do
      context "when the project receives shared sprints" do
        let(:permissions) { %i[view_sprints] }
        let(:project) { create(:project, sprint_sharing: "receive_shared") }

        it "shows the receive description without a settings link" do
          expect(page).to have_text(/This project receives shared sprints/)
          expect(page).to have_no_link("project settings")
        end
      end

      context "when the user can create sprints" do
        let(:permissions) { %i[create_sprints] }

        it "shows the create description without a settings link" do
          expect(page).to have_text("To start planning your sprint, create one here.")
          expect(page).to have_no_link("project settings")
        end
      end

      context "when the user cannot create sprints" do
        let(:permissions) { %i[view_sprints] }

        it "shows the no_actions description" do
          expect(page).to have_text("No sprints are available for this project yet.")
        end
      end
    end
  end

  describe "with sprints" do
    let(:sprints) { create_list(:sprint, 2, project:) }

    before do
      create(:work_package, sprint_id: sprints.first.id, project:)
      create(:work_package, sprint_id: sprints.last.id, project:)

      render_component
    end

    it "does not render the blankslate" do
      expect(page).to have_no_text("No sprints present yet")
    end

    it "renders the sprints heading with the work package count" do
      expect(page).to have_css("h3", text: "Sprints")
      expect(page).to have_css(".Counter.Counter--primary", text: "2")
    end

    it "renders a SprintComponent for each sprint" do
      sprints.each do |sprint|
        expect(page).to have_css(".Box#sprint_#{sprint.id}")
      end
    end
  end

  describe "leftover banner" do
    let(:banner_text) do
      "One or more sprints in this workspace are in conflict with the sprint sharing settings. " \
        "You can resolve this by moving the contained work packages to the backlog or an eligible sprint."
    end
    let(:own_sprint) { create(:sprint, project:) }
    let(:leftover_sprint) { create(:sprint, project: create(:project)) }

    before do
      create(:work_package, project:, sprint: leftover_sprint)
      render_component
    end

    context "when a shown sprint is a leftover" do
      let(:sprints) { [own_sprint, leftover_sprint] }

      it "renders the warning banner above the sprints" do
        expect(page).to have_test_selector("op-sprints--leftover-banner", text: banner_text)
        expect(page).to have_css(".Banner--warning", text: banner_text)
        expect(page).to have_xpath(
          "//*[@data-test-selector='op-sprints--leftover-banner']/following::*[@id='sprint_#{own_sprint.id}']"
        )
      end
    end

    context "when no shown sprint is a leftover" do
      let(:sprints) { [own_sprint] }

      it "does not render the warning banner" do
        expect(page).to have_css("h3", text: "Sprints")
        expect(page).to have_no_test_selector("op-sprints--leftover-banner")
      end
    end
  end
end
