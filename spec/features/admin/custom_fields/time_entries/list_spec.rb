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
require_relative "../shared_custom_field_expectations"

RSpec.describe "List custom fields edit", :js do
  shared_let(:admin) { create(:admin) }

  let(:index_cf_page) { Pages::CustomFields::Index.new }
  let(:hierarchy_page) { Pages::CustomFields::Hierarchy.new }

  current_user { admin }

  before do
    index_cf_page.visit_page("Spent time")
  end

  it "can create and edit list custom fields (#37654)" do
    index_cf_page.expect_none_listed
    index_cf_page.click_to_create_new_custom_field("List")

    fill_in "custom_field_name", with: "My List CF"

    click_on "Save"

    index_cf_page.expect_flash(message: "Successful creation.")

    cf = CustomField.find_by!(name: "My List CF")
    expect(cf).to be_a(TimeEntryCustomField)

    hierarchy_page.add_custom_field_state(cf)
    hierarchy_page.switch_tab "Values"
    hierarchy_page.add_items("A")
    expect(cf.top_level_items.pluck(:label)).to eq %w(A)

    hierarchy_page.open_action_menu_for("A")
    click_on "Edit"
    fill_in "Value label", with: "B", fill_options: { clear: :backspace }
    click_on "Save"

    hierarchy_page.expect_items("B")
    expect(cf.top_level_items.pluck(:label)).to eq %w(B)
  end

  it_behaves_like "list custom fields", "Spent time"
end
