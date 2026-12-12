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
  def item(title, href = "/#{title.downcase}", **)
    OpenProject::Menu::SubmenuItem.new(title:, href:, selected: false, **)
  end

  def root(*children)
    OpenProject::Menu::SubmenuGroup.new(header: nil, children:)
  end

  def group(header, *children)
    OpenProject::Menu::SubmenuGroup.new(header:, children:)
  end

  let(:searchable) { false }
  let(:create_btn_options) { nil }
  let(:menu_items) { [root(item("Inbox"), item("Mentioned", selected: true))] }

  subject(:rendered) do
    render_inline(described_class.new(sidebar_menu_items: menu_items, searchable:, create_btn_options:))
    page
  end

  def label_of(title)
    rendered.find(".filter-target-visible-text", text: title)
  end

  it "renders a group named by a visually hidden heading with the shared sidebar class" do
    expect(rendered).to have_selector(:role, "group", accessible_name: "Submenu", class: "op-sidebar-nav-list")
    expect(rendered).to have_no_element(:nav)
    expect(rendered).to have_no_css("div[aria-label]")
  end

  it "renders top-level items as links and marks only the selected one as current" do
    expect(rendered).to have_link "Inbox", href: "/inbox"
    expect(rendered).to have_link(current: "page", count: 1)
    expect(rendered).to have_link("Mentioned", current: "page")
  end

  context "with a group" do
    let(:menu_items) { [group("Shared", item("Team", "/team"))] }

    it "renders an expanded group button with its children as links" do
      expect(rendered).to have_button "Shared", aria: { expanded: "true" }
      expect(rendered).to have_link "Team", href: "/team"
    end
  end

  context "with counts" do
    let(:menu_items) { [root(item("Inbox", count: 3), item("Empty", count: 0))] }

    it "shows a non-zero counter and hides a zero one" do
      expect(rendered).to have_css(".Counter", text: "3")
      expect(rendered).to have_no_css(".Counter", text: "0", visible: :visible)
    end
  end

  context "with large counts on top-level and grouped items" do
    let(:menu_items) do
      [root(item("Inbox", count: 1500)), group("Shared", item("Team", "/team", count: 1500))]
    end

    it "rounds them" do
      expect(rendered.find_link("Inbox")).to have_css(".Counter", text: "1.5k")
      expect(rendered.find_link("Team")).to have_css(".Counter", text: "1.5k")
    end
  end

  context "with counts on top-level and grouped items" do
    let(:menu_items) do
      [root(item("Inbox", count: 3)), group("Shared", item("Team", "/team", count: 5))]
    end

    it "uses the primary scheme at the top level and the secondary scheme in groups" do
      expect(rendered.find_link("Inbox")).to have_css(".Counter.Counter--primary", text: "3")
      expect(rendered.find_link("Team")).to have_css(".Counter.Counter--secondary", text: "5")
    end
  end

  context "with an Enterprise icon" do
    let(:menu_items) { [root(item("Shared", show_enterprise_icon: true))] }

    it "renders the icon beside the label" do
      expect(rendered).to have_octicon(:"op-enterprise-addons", aria: { label: "Enterprise edition" })
      expect(label_of("Shared")).to have_octicon(:"op-enterprise-addons", aria: { label: "Enterprise edition" })
    end
  end

  context "with a favorited item" do
    let(:menu_items) { [root(item("Mine", favorited: true))] }

    it "renders the star beside the label" do
      expect(label_of("Mine")).to have_octicon(:"star-fill", aria: { label: "Favorite" })
    end
  end

  context "with a counter, Enterprise and favorite on one item" do
    let(:menu_items) { [root(item("Shared", count: 2, show_enterprise_icon: true, favorited: true))] }

    it "renders all three" do
      expect(rendered).to have_css(".Counter", text: "2")
      expect(rendered).to have_octicon(:"op-enterprise-addons", aria: { label: "Enterprise edition" })
      expect(rendered).to have_octicon(:"star-fill", aria: { label: "Favorite" })
    end
  end

  context "with a counter and Enterprise icon only" do
    let(:menu_items) { [root(item("Shared", count: 2, show_enterprise_icon: true))] }

    it "renders both" do
      expect(rendered).to have_css(".Counter", text: "2")
      expect(rendered).to have_octicon(:"op-enterprise-addons", aria: { label: "Enterprise edition" })
    end
  end

  context "when searchable" do
    let(:searchable) { true }

    it "renders a labeled search field and filterable items" do
      expect(rendered).to have_field "Search"
      expect(rendered).to have_css("li[data-filter--filter-list-target=searchItem]", count: 2)
      expect(label_of("Inbox")).to have_text("Inbox")
    end

    it "keeps a polite status wrapper around the initially hidden no-results message" do
      status = rendered.find('[role="status"][aria-live="polite"]')
      expect(status[:class].to_s.split).not_to include("d-none")

      expect(status).to have_test_selector(
        "op-submenu--search-no-results",
        text: I18n.t("js.autocompleter.notFoundText"),
        visible: :all
      )
      expect(find_test_selector("op-submenu--search-no-results", visible: :all)[:class].split).to include("d-none")
      expect(status).to have_css(".blankslate h3", text: I18n.t("js.autocompleter.notFoundText"), visible: :all)
    end
  end

  it "does not render a status when the submenu is not searchable" do
    expect(rendered).to have_no_css('[role="status"]')
  end

  context "with create_btn_options" do
    let(:create_btn_options) { { btn_text: "New thing", href: "/things/new", module_key: "thing" } }

    it "renders a link button" do
      expect(rendered).to have_link "New thing", href: "/things/new"
    end
  end

  context "without items" do
    let(:menu_items) { [] }

    it "renders nothing" do
      expect(rendered.text).to be_blank
      expect(rendered).to have_no_css(".op-sidebar-nav-list", visible: :all)
    end
  end

  context "without an item list" do
    subject(:rendered) { render_inline(described_class.new) }

    it "renders nothing" do
      expect(rendered.text).to be_blank
    end
  end
end
