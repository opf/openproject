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

RSpec.describe WorkPackages::Admin::Settings::VersionsAndCategoriesComponent, type: :component do
  subject(:component) { described_class.new(target_versions_state:, categories_state:) }

  let(:banner_text) { "There are important upcoming changes to versions and categories." }

  context "when both target versions and categories are completed" do
    let(:target_versions_state) { :completed }
    let(:categories_state) { :completed }

    before { render_inline(component) }

    it "renders one merged recent changes box" do
      expect(page).to have_heading("Recent changes", level: 2, count: 1)
      expect(page).to have_text("The “Version” field has now been renamed “Target versions” and allows multiple values.")
      expect(page).to have_text("The “Category” field has now been renamed “Categories” and allows multiple values.")
      expect(page).to have_link(
        "our documentation",
        href: OpenProject::Static::Links.url_for(:versions_and_categories_documentation)
      )
    end

    it "renders neither the banner, the subheads nor the sections" do
      expect(page).to have_no_text(banner_text)
      expect(page).to have_no_heading("Target versions")
      expect(page).to have_no_heading("Categories")
      expect(page).to have_no_test_selector("target-versions-section")
      expect(page).to have_no_test_selector("categories-section")
    end
  end

  context "when both target versions and categories require action" do
    let(:target_versions_state) { :action_required }
    let(:categories_state) { :action_required }

    before { render_inline(component) }

    it "renders one combined action view" do
      expect(page).to have_text(banner_text)
      expect(page).to have_heading("Planned changes in a future release", level: 2, count: 1)
      expect(page).to have_text("The “Version” field will be renamed “Target versions”.")
      expect(page).to have_text("The “Category” field will be renamed “Categories”.")
      expect(page).to have_text(
        "Both of these fields are currently single-value. " \
        "They will both be converted to allow multiple values in a future release."
      )
      expect(page).to have_heading("Action required", level: 2, count: 1)
      expect(page).to have_text(
        "You can choose to manually run the conversion to enable multiple values before this automatic migration happens."
      )
      expect(page).to have_link("Enable multiple values", count: 1)
    end

    it "renders neither the subheads nor the separate sections" do
      expect(page).to have_no_heading("Target versions")
      expect(page).to have_no_heading("Categories")
      expect(page).to have_no_test_selector("target-versions-section")
      expect(page).to have_no_test_selector("categories-section")
    end
  end

  context "when both require action but categories is not writable" do
    let(:target_versions_state) { :action_required }
    let(:categories_state) { :action_required }

    before do
      allow(Setting).to receive(:work_package_multiple_categories_writable?).and_return(false)
      render_inline(component)
    end

    it "renders the separate sections" do
      expect(page).to have_heading("Target versions")
      expect(page).to have_heading("Categories")
      expect(page).to have_test_selector("target-versions-section")
      expect(page).to have_test_selector("categories-section")
    end
  end

  context "when target versions is completed and categories requires action" do
    let(:target_versions_state) { :completed }
    let(:categories_state) { :action_required }

    before { render_inline(component) }

    it "renders the banner, both subheads and both sections" do
      expect(page).to have_text(banner_text)
      expect(page).to have_heading("Target versions")
      expect(page).to have_heading("Categories")
      expect(page).to have_test_selector("target-versions-section")
      expect(page).to have_test_selector("categories-section")
    end
  end

  context "when target versions is completed and categories is planned" do
    let(:target_versions_state) { :completed }
    let(:categories_state) { :planned }

    before { render_inline(component) }

    it "keeps the banner and does not merge" do
      expect(page).to have_text(banner_text)
      expect(page).to have_no_text("The “Version” field has now been renamed “Target versions” and allows")
      expect(page).to have_no_text("The “Category” field has now been renamed “Categories” and allows")
    end
  end

  context "when target versions requires action and categories is completed" do
    let(:target_versions_state) { :action_required }
    let(:categories_state) { :completed }

    before { render_inline(component) }

    it "keeps the banner and does not merge" do
      expect(page).to have_text(banner_text)
      expect(page).to have_no_text("The “Version” field has now been renamed “Target versions” and allows")
      expect(page).to have_no_text("The “Category” field has now been renamed “Categories” and allows")
    end
  end
end
