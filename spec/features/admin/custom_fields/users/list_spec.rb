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
require_relative "format_field_expectations"

RSpec.describe "users list custom fields", :js do
  let(:user) { create(:admin) }
  let(:section) { create(:user_custom_field_section, name: "Test section") }
  let(:cf_page) { Pages::Admin::Settings::UserCustomFields::Index.new }
  let(:hierarchy_page) { Pages::CustomFields::Hierarchy.new }

  current_user { user }

  before { section }

  it "has the values in the right order" do
    cf_page.visit!
    cf_page.click_to_create_new_custom_field "List"

    fill_in "custom_field_name", with: "Operating System"
    select section.name, from: "custom_field_custom_field_section_id"
    check "multi_value"

    click_on "Save"

    expect(page).to have_text("Successful creation")
    expect(page).to have_field("multi_value", checked: true)

    within_test_selector("user_attribute_detail_header") { click_on "Values" }
    hierarchy_page.add_items("Windows", "Linux", "Solaris")

    hierarchy_page.open_action_menu_for("Solaris")
    click_on "Move to top"

    hierarchy_page.expect_items("Solaris", "Windows", "Linux")
    expect(CustomField.find_by!(name: "Operating System").top_level_items.pluck(:label))
      .to eq(%w[Solaris Windows Linux])
  end

  it_behaves_like "expected fields for the User custom field's format", "List"
end
