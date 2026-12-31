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

RSpec.describe "Boards active sprint", type: :rails_request, with_flag: :server_sprint_board do
  shared_let(:user) { create(:user) }
  shared_let(:project) do
    create(:project, member_with_permissions: { user => %i[view_sprints view_work_packages show_board_views] })
  end
  shared_let(:status_new) { create(:status, name: "New") }
  shared_let(:status_in_progress) { create(:status, name: "In progress") }
  shared_let(:status_unused) { create(:status, name: "Unused") }

  let(:path) { "/projects/#{project.identifier}/boards/active_sprint" }
  let(:board) { Capybara.string(response.body) }

  current_user { user }

  context "with an active sprint" do
    let!(:sprint) { create(:sprint, :active, project:) }
    let!(:first_in_progress) { create(:work_package, project:, sprint:, status: status_in_progress, position: 1) }
    let!(:new_work_package) { create(:work_package, project:, sprint:, status: status_new, position: 2) }
    let!(:second_in_progress) { create(:work_package, project:, sprint:, status: status_in_progress, position: 3) }
    let!(:other_work_package) { create(:work_package, project:, status: status_unused) }

    before { get path }

    it "renders a column per used status in status order" do
      expect(response).to have_http_status(:ok)

      columns = board.all("[data-test-selector^='sprint-board-column-']").pluck("data-test-selector")
      expect(columns).to eq(["sprint-board-column-#{status_new.id}", "sprint-board-column-#{status_in_progress.id}"])
    end

    it "orders the cards within a column by their sprint position" do
      column = board.find("[data-test-selector='sprint-board-column-#{status_in_progress.id}']")
      cards = column.all("[data-test-selector^='work-package-']").pluck("data-test-selector")

      expect(cards).to eq(["work-package-#{first_in_progress.id}", "work-package-#{second_in_progress.id}"])
    end

    it "renders the sprint in the page header" do
      expect(board).to have_css("h1, h2", text: sprint.name)
      expect(board).to have_link("Boards", href: "/projects/#{project.identifier}/boards")
      expect(board).to have_text("#{project.name}: #{sprint.name}")
      expect(board).to have_title("#{project.name}: #{sprint.name}", exact: false)
    end

    it "does not render work packages outside the sprint" do
      expect(board).to have_no_css("[data-test-selector='work-package-#{other_work_package.id}']")
    end
  end

  context "with a sprint id" do
    before { project.update!(allow_multiple_active_sprints: true) }

    let!(:first_sprint) { create(:sprint, :active, project:, name: "First sprint", start_date: 2.days.ago) }
    let!(:second_sprint) { create(:sprint, :active, project:, name: "Second sprint", start_date: 1.day.ago) }
    let!(:planned_sprint) { create(:sprint, project:) }

    it "renders the requested active sprint" do
      get "/projects/#{project.identifier}/boards/active_sprints/#{second_sprint.id}"

      expect(response).to have_http_status(:ok)
      expect(board).to have_css("h1, h2", text: second_sprint.name)
    end

    it "responds with not found for a sprint that is not active" do
      get "/projects/#{project.identifier}/boards/active_sprints/#{planned_sprint.id}"

      expect(response).to have_http_status(:not_found)
    end
  end

  context "without an active sprint" do
    before do
      create(:sprint, project:)
      get path
    end

    it "renders a blankslate" do
      expect(response).to have_http_status(:ok)
      expect(board).to have_text("There is no active sprint")
      expect(board).to have_no_css("[data-test-selector='sprint-board']")
    end
  end

  context "without the view_sprints permission" do
    current_user { create(:user, member_with_permissions: { project => %i[view_work_packages show_board_views] }) }

    it "denies access" do
      get path

      expect(response).to have_http_status(:forbidden)
    end
  end

  context "without the show_board_views permission" do
    current_user { create(:user, member_with_permissions: { project => %i[view_work_packages view_sprints] }) }

    it "denies access" do
      get path

      expect(response).to have_http_status(:forbidden)
    end
  end
end
