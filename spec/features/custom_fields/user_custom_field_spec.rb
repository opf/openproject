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
require "support/pages/work_packages/abstract_work_package"

RSpec.describe "single user custom values", :js do
  shared_let(:admin) { create(:admin) }
  shared_let(:type) { create(:type) }
  shared_let(:project) { create(:project, types: [type]) }
  shared_let(:role) { create(:project_role) }
  shared_let(:work_package) { create(:work_package, project:, type:, author: admin) }

  shared_let(:custom_field) do
    create(:user_wp_custom_field, name: "Reviewer", types: [type])
  end

  shared_let(:user) do
    create(:user, firstname: "Da Real", lastname: "User", member_with_roles: { project => role })
  end
  shared_let(:group) { create(:group, name: "groupfoo", member_with_roles: { project => role }) }
  shared_let(:placeholder) do
    create(:placeholder_user, name: "PLACEHOLDER", member_with_roles: { project => role })
  end

  let(:wp_page) { Pages::FullWorkPackage.new work_package }
  let(:cf_edit_field) do
    field = wp_page.edit_field custom_field.attribute_name(:camel_case)
    field.field_type = "op-user-autocompleter"
    field
  end

  before do
    login_as admin
    wp_page.visit!
    wait_for_network_idle
  end

  def reviewer
    work_package.reload.custom_value_for(custom_field).typed_value
  end

  it "assigns a user, a group and a placeholder, then clears the value" do
    [["Da Real", user], ["groupfoo", group], ["PLACEHOLDER", placeholder]].each do |query, principal|
      cf_edit_field.activate!
      cf_edit_field.set_value query

      wp_page.expect_and_dismiss_toaster(message: "Successful update.")
      cf_edit_field.expect_state_text principal.name
      expect(reviewer).to eq principal
    end

    cf_edit_field.unset_value

    wp_page.expect_and_dismiss_toaster(message: "Successful update.")
    cf_edit_field.expect_state_text "-"
    expect(reviewer).to be_nil
  end
end
