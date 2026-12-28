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

RSpec.describe OpenProject::Common::SubmenuComponent, type: :component do
  let(:menu_items) { [OpenProject::Menu::MenuGroup.new(header: nil, children: [])] }

  it "keeps a polite status wrapper around the initially hidden no-results message" do
    render_inline(described_class.new(sidebar_menu_items: menu_items, searchable: true))

    status = page.find('[role="status"][aria-live="polite"]')
    expect(status[:class].to_s.split).not_to include("d-none")

    expect(status).to have_test_selector(
      "op-submenu--search-no-results",
      text: I18n.t("js.autocompleter.notFoundText"),
      visible: :all
    )
    expect(find_test_selector("op-submenu--search-no-results", visible: :all)[:class].split).to include("d-none")
    expect(status).to have_css(".blankslate h3", text: I18n.t("js.autocompleter.notFoundText"), visible: :all)
  end

  it "does not render a status when the submenu is not searchable" do
    render_inline(described_class.new(sidebar_menu_items: menu_items))

    expect(page).to have_no_css('[role="status"]')
  end
end
