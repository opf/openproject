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

RSpec.describe "Work package show page" do
  let(:user) { create(:admin) }
  let(:project) { create(:project) }
  let(:grand_parent) do
    build(:work_package,
          project:)
  end
  let(:parent) do
    build(:work_package,
          project:,
          parent: grand_parent)
  end
  let(:work_package) do
    build(:work_package,
          project:,
          parent:,
          assigned_to: user,
          responsible: user)
  end

  before do
    login_as(user)
    work_package.save!
  end

  it "all different angular based work package views", :js do
    wp_page = Pages::FullWorkPackage.new(work_package)

    wp_page.visit!

    wp_page.expect_attributes type: work_package.type.name.upcase,
                              status: work_package.status.name,
                              priority: work_package.priority.name,
                              assignee: work_package.assigned_to.name,
                              responsible: work_package.responsible.name
  end

  it "navigates the breadcrumb (#69640)", :js do
    wp_page = Pages::FullWorkPackage.new(work_package)

    wp_page.visit!

    # Navigate to parent element
    click_on accessible_name: parent.subject, exact: true
    expect(page).to have_test_selector "op-wp-breadcrumb-parent", text: grand_parent.subject, wait: 10

    expect(page).to have_current_path project_work_package_path(project, parent, "activity")

    # Go back
    page.go_back
    expect(page).to have_test_selector "op-wp-breadcrumb-parent", text: parent.subject, wait: 10

    # Navigate to Grandparent
    click_on accessible_name: grand_parent.subject, exact: true
    expect(page).to have_current_path project_work_package_path(project, grand_parent, "activity"), wait: 10
  end

  context "as an accessible page" do
    it "is AXe clean", :js, :selenium do
      wp_page = Pages::FullWorkPackage.new(work_package)
      wp_page.visit!
      wp_page.expect_attributes type: work_package.type.name.upcase
      expect(page).to be_axe_clean
    end

    it "exposes the related information panel as a region landmark", :js do
      wp_page = Pages::FullWorkPackage.new(work_package)
      wp_page.visit!

      within_main do
        expect(page).to have_selector(:region, I18n.t("js.work_packages.label_related_information"))
      end
    end
  end
end
