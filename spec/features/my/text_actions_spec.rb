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

RSpec.describe "Managing personal text actions", :js, with_ee: %i[text_assistant], with_flag: { ai_text_actions: true } do
  shared_let(:user) { create(:user) }

  current_user { user }

  def row_selector(action)
    "text-action-row-#{action.id}"
  end

  def within_row_menu(action, &)
    within_test_selector(row_selector(action)) do
      find_test_selector("text-action-menu").click_link_or_button
      within("anchored-position", &)
    end
  end

  def toggle_label(action)
    I18n.t("admin.text_actions.row_component.label_toggle", label: action.label)
  end

  it "creates, edits, reorders, toggles and deletes personal actions" do
    other = create(:ai_text_action, label: "Make it friendly", user:)

    visit my_account_path
    within("#menu-sidebar") { click_on "Text assistant" }
    expect(page).to have_current_path(my_text_actions_path)

    find_test_selector("add-text-action-button").click
    fill_in "Label", with: "Shorten"
    fill_in "Prompt", with: "Shorten this to three sentences."
    wait_for_turbo(wait: 10) { click_on "Create" }

    expect(page).to have_current_path(my_text_actions_path)
    expect_flash(message: "Successful creation.")
    action = AI::TextAction.find_by!(label: "Shorten")
    expect(action.user).to eq(user)

    within_test_selector(row_selector(action)) { click_on "Shorten" }
    fill_in "Label", with: "Shorten a lot"
    wait_for_turbo(wait: 10) { click_on "Save" }
    expect_flash(message: "Successful update.")
    expect(action.reload.label).to eq("Shorten a lot")

    wait_for_turbo_stream do
      within_row_menu(other) { click_on "Move to bottom" }
    end
    expect(AI::TextAction.personal_for(user).ordered.ids).to eq([action.id, other.id])

    find(:button, accessible_name: toggle_label(action)).click
    expect(page).to have_button(accessible_name: toggle_label(action), aria: { pressed: false })
    wait_for_network_idle
    expect(action.reload).not_to be_active

    within_row_menu(action) { click_on "Delete" }
    page.within_modal("Delete action") { click_on "Delete" }
    expect_flash(message: "Successful deletion.")
    expect(AI::TextAction.where(id: action.id)).not_to exist
  end

  it "explains that user-defined actions are disallowed", with_settings: { ai_text_actions_user_defined: false } do
    create(:ai_text_action, label: "Make it friendly", user:)

    visit my_text_actions_path

    expect(page).to have_test_selector("personal-text-actions-disallowed-banner")
    expect(page).to have_no_text("Make it friendly")
    within("#menu-sidebar") { expect(page).to have_no_link("Text assistant") }
  end
end
