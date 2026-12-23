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

require "support/pages/page"

module Pages
  class BoardListPage < Page
    def visit!
      raise "Define how to visit me"
    end

    def expect_create_button
      expect(page).to have_test_selector "add-board-button"
    end

    def expect_no_create_button
      expect(page).not_to have_test_selector "add-board-button"
    end

    def expect_delete_buttons(*boards)
      within "#content-wrapper" do
        boards.each do |board|
          expect(page).to have_css "[data-test-selector='board-remove-#{board.id}']"
          expect(page).to have_link(accessible_name: "Delete #{board.name}", exact: true)
        end
      end
    end

    def expect_no_delete_buttons(*boards)
      within "#content-wrapper" do
        boards.each do |board|
          expect(page).to have_no_css "[data-test-selector='board-remove-#{board.id}']"
        end
      end
    end

    def expect_boards_listed(*boards)
      expected_board_names = board_names_for(boards)

      within "#content-wrapper" do
        expected_board_names.each do |board_name|
          expect(page).to have_css("td.name", text: board_name)
        end
      end
    end

    def expect_boards_listed_in_order(*boards)
      within "#content-wrapper" do
        listed_board_names = all("td.name").map(&:text)
        expect_board_names = board_names_for(boards)

        expect(listed_board_names).to match_array(expect_board_names)
      end
    end

    def expect_boards_not_listed(*boards)
      unexpected_board_names = board_names_for(boards)

      within "#content-wrapper" do
        unexpected_board_names.each do |board_name|
          expect(page).to have_no_css("td.title", text: board_name)
        end
      end
    end

    def board_names_for(boards)
      boards.map { |board| board.to_s == board ? board : board.name }
    end

    def expect_no_boards_listed
      within "#content-wrapper" do
        expect(page).to have_text I18n.t(:no_results_title_text)
      end
    end

    def expect_to_be_on_page(number)
      within ".PaginationContainer" do
        expect(page).to have_css("a.Page", text: number, aria: { current: "page" })
      end
    end

    def to_page(number)
      within ".op-pagination--pages" do
        click_link number.to_s
      end
    end
  end
end
