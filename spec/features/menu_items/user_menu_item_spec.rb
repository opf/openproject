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

RSpec.describe "User menu items", :js do
  let(:user) { create(:user) }
  let(:user_menu) { Components::UserMenu.new }

  current_user { user }

  before do
    visit home_path
    user_menu.open
  end

  it "bundles the personal pages and keeps the account settings and sign out at the bottom" do
    expect(page).to have_heading("Organize myself")
    within("#op-app-header--user-menu-list") do
      expect(page).to have_link("Dashboard")
      expect(page).to have_link("Activity")
      expect(page).to have_no_link("Account settings")
    end

    within("#op-app-header--user-menu-footer") do
      expect(page.all("a").map(&:text)).to eq(["Account settings", "Sign out"])
    end
  end

  it "places them at the very bottom, however short the list above is" do
    bottom = page.evaluate_script(<<~JS)
      document.querySelector("dialog[open]").getBoundingClientRect().bottom -
        document.querySelector("#op-app-header--user-menu-footer").getBoundingClientRect().bottom
    JS

    expect(bottom).to be < 20
  end

  context "on a low window" do
    include_context "with mobile screen size", 1200, 320

    it "still shows them" do
      user_menu.open

      expect(page.find("#op-app-header--user-menu-footer a", text: "Sign out")).not_to be_obscured
    end
  end

  context "as an administrator" do
    let(:user) { create(:admin) }

    it "does not offer the administration, which is not personal" do
      expect(page).to have_css("#op-app-header--user-menu-footer")
      expect(page).to have_no_link("Administration")
    end

    it "leads to pages with a personal sidebar" do
      within("#op-app-header--user-menu-list") { click_on "Dashboard" }

      within("#main-menu") do
        expect(page).to have_link("Dashboard")
        expect(page).to have_no_link("Work packages")
      end
    end
  end
end
