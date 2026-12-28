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

RSpec.describe "Work Packages", "index view", :js, :selenium do
  shared_let(:user) { create(:admin) }
  shared_let(:project) { create(:project, enabled_module_names: %w[work_package_tracking]) }

  let(:wp_table) { Pages::WorkPackagesTable.new(project) }

  current_user { user }

  context "within a global context" do
    before do
      visit root_path
    end

    it "is reachable by clicking the global menu item" do
      within("#main-menu") do
        click_link "Work packages"
      end

      expect(page).to have_current_path(work_packages_path)

      within("#content") do
        wp_table.expect_title("All open", editable: true)
        expect(page).to have_heading("No work packages to display.", level: 3)
      end

      expect(page).to be_axe_clean
    end
  end

  context "within a project-specific context" do
    it "is reachable by clicking the sidebar menu item" do
      visit project_path(project)

      within("#content") do
        expect(page).to have_heading project.name
      end

      within("#main-menu") do
        click_link "Work packages"
      end

      expect(page).to have_current_path(project_work_packages_path(project))

      within("#content") do
        wp_table.expect_title("All open", editable: true)
        expect(page).to have_heading("No work packages to display.", level: 3)
      end

      expect(page).to be_axe_clean
    end
  end

  context "with the split view open" do
    let!(:work_package) { create(:work_package, project:) }
    let!(:other_work_package) { create(:work_package, project:) }
    let(:split_view_label) { I18n.t("work_packages.split_view.work_package_details") }

    it "exposes the split view as a single region inside main" do
      wp_table.visit!
      wp_table.expect_work_package_listed(work_package, other_work_package)

      wp_table.open_split_view(work_package).expect_open
      within_main do
        expect(page).to have_selector(:region, split_view_label, count: 1)
      end

      wp_table.open_split_view(other_work_package).expect_open
      within_main do
        expect(page).to have_selector(:region, split_view_label, count: 1)
      end

      expect(page).to be_axe_clean
    end
  end
end
