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

RSpec.describe "layouts/admin" do
  shared_let(:admin) { create(:admin) }

  include Redmine::MenuManager::MenuHelper

  helper Redmine::MenuManager::MenuHelper

  before do
    without_partial_double_verification do
      parent_menu_item = Object.new
      allow(parent_menu_item).to receive(:name).and_return :root
      allow(view).to receive_messages(current_menu_item: :authentication_settings, current_user: admin,
                                      admin_first_level_menu_entry: parent_menu_item)

      allow(controller).to receive(:default_search_scope)
      allow(view).to receive(:render_to_string)
    end

    allow(User).to receive(:current).and_return admin
  end

  describe "sidebar landmarks" do
    before { render }

    it "wraps the sidebar lists in one named navigation landmark" do
      sidebar = Capybara.string(rendered).find(:navigation, "Side Menu", id: "main-menu")
      expect(sidebar).to have_no_element(:nav, visible: :all)
      expect(sidebar).to have_element(:div, role: "group", class: "op-sidebar-nav-list", minimum: 1, visible: :all) { |list|
        list["aria-labelledby"].present?
      }
      expect(sidebar).to have_no_css("div[aria-label]", visible: :all)
    end
  end

  # All password-based authentication is to be hidden and disabled when password login is `none`.
  # This includes LDAP.
  describe "LDAP authentication menu entry" do
    context "with password login enabled" do
      before do
        allow(Users::PasswordLogin).to receive(:none?).and_return(false)
        render
      end

      it "is shown" do
        expect(rendered).to have_link("LDAP connections")
      end
    end

    context "with password login disabled" do
      before do
        allow(Users::PasswordLogin).to receive(:none?).and_return(true)
        render
      end

      it "is hidden" do
        expect(rendered).to have_link("Login and registration")
        expect(rendered).to have_no_link("LDAP connections", visible: :all)
      end
    end
  end
end
