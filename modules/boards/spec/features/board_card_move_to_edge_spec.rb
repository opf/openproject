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
require_relative "support/board_page"

RSpec.describe "Moving a board card to the top or bottom of its list", :js do
  let(:project) { create(:project, enabled_module_names: %i[work_package_tracking board_view]) }
  let(:permissions) do
    %i[show_board_views manage_board_views view_work_packages edit_work_packages manage_public_queries]
  end
  let(:role) { create(:project_role, permissions:) }
  let(:user) { create(:user, member_with_roles: { project => role }) }

  let!(:priority) { create(:default_priority) }
  let!(:status) { create(:default_status) }
  let!(:first) { create(:work_package, project:, subject: "First") }
  let!(:second) { create(:work_package, project:, subject: "Second") }
  let!(:third) { create(:work_package, project:, subject: "Third") }

  let(:board_view) { create(:board_grid_with_query, project:) }
  let(:query) { board_view.contained_queries.first }
  let(:board_page) { Pages::Board.new(board_view) }
  let(:context_menu) { Components::WorkPackages::ContextMenu.new }

  before do
    [first, second, third].each_with_index do |wp, index|
      query.ordered_work_packages.create!(work_package: wp, position: index * 16384)
    end

    login_as(user)
    board_page.visit!
    board_page.expect_cards_in_order("List 1", first, second, third)
  end

  def ordered_subjects
    query.ordered_work_packages.reload.order(:position).map { |o| o.work_package.subject }
  end

  it "moves a card to the top and to the bottom" do
    context_menu.open_for(third, card_view: true)
    context_menu.choose_in_submenu I18n.t("js.button_move_to_position"), I18n.t("js.label_sort_highest")

    board_page.expect_cards_in_order("List 1", third, first, second)
    wait_for { ordered_subjects }.to eq %w[Third First Second]
    wait_for_network_idle

    context_menu.open_for(third, card_view: true)
    context_menu.choose_in_submenu I18n.t("js.button_move_to_position"), I18n.t("js.label_sort_lowest")

    board_page.expect_cards_in_order("List 1", first, second, third)
    wait_for { ordered_subjects }.to eq %w[First Second Third]
  end

  it "disables the move that would not change the order" do
    context_menu.open_for(first, card_view: true)
    context_menu.open_submenu I18n.t("js.button_move_to_position")

    within(:menu, I18n.t("js.button_move_to_position")) do
      expect(page).to have_selector(:menuitem, I18n.t("js.label_sort_highest"), disabled: true)
      expect(page).to have_selector(:menuitem, I18n.t("js.label_sort_lowest"), disabled: false)
    end
  end

  context "without the permission to reorder the list" do
    let(:permissions) { %i[show_board_views view_work_packages] }

    it "does not offer the moves" do
      context_menu.open_for(third, card_view: true)
      context_menu.expect_no_submenu I18n.t("js.button_move_to_position")
    end
  end
end
