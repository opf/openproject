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

RSpec.describe OpenProject::Common::MainMenu::NavListComponent, type: :component do
  def menu_item(name, url = "/#{name}", **options)
    Redmine::MenuManager::MenuItem.new(name, url, options)
  end

  def entry(node, target: node, descendant_names: [], href: "/#{target.name}")
    OpenProject::Menu::Entry.new(node:, target:, href:, children: [], descendant_names:)
  end

  let(:overview) { menu_item(:overview, caption: "Overview") }
  let(:work_packages) { menu_item(:wp, caption: "Work packages") }
  let(:entries) { [entry(overview), entry(work_packages)] }
  let(:selected_item_id) { nil }
  let(:descend_names) { [] }
  let(:system_arguments) { {} }

  subject(:rendered_component) do
    render_inline(
      described_class.new(entries:, project: nil, selected_item_id:, descend_names:,
                          heading: "Main menu", **system_arguments)
    )
    page
  end

  it "renders a link per entry in a group named by a visually hidden heading" do
    expect(rendered_component).to have_selector(:role, "group", accessible_name: "Main menu", class: "op-sidebar-nav-list")
    expect(rendered_component).to have_no_element(:nav)
    expect(rendered_component).to have_no_css("[aria-label='Main menu']")
    expect(rendered_component).to have_link("Overview", href: "/overview")
    expect(rendered_component).to have_link("Work packages", href: "/wp")
  end

  it "marks each list item with the node name" do
    expect(rendered_component).to have_element(:li, "data-name": "overview")
    expect(rendered_component).to have_element(:li, "data-name": "wp")
  end

  context "when the target differs from the node" do
    let(:entries) { [entry(work_packages, target: menu_item(:wp_child))] }

    it "links to the target" do
      expect(rendered_component).to have_link("Work packages", href: "/wp_child")
    end
  end

  context "when an item is selected" do
    let(:selected_item_id) { :overview }

    it "marks it as the current page" do
      expect(rendered_component).to have_link("Overview", href: "/overview", current: "page")
      expect(rendered_component).to have_no_link("Work packages", current: "page")
    end
  end

  context "with two items linking to the current page" do
    let(:entries) do
      [entry(overview, href: "/projects"), entry(work_packages, href: "/projects")]
    end

    subject(:rendered_component) do
      with_request_url("/projects") do
        render_inline(described_class.new(entries:, project: nil, selected_item_id:, heading: "Main menu"))
      end
      page
    end

    context "when one is selected" do
      let(:selected_item_id) { :wp }

      it "marks only that one as the current page" do
        expect(rendered_component).to have_link("Work packages", current: "page")
        expect(rendered_component).to have_no_link("Overview", current: "page")
      end
    end

    context "when neither is selected" do
      it "marks neither as the current page" do
        expect(rendered_component).to have_no_link(current: "page")
      end
    end
  end

  context "when a descendant is selected" do
    let(:entries) { [entry(overview), entry(work_packages, descendant_names: %i[wp_child])] }
    let(:selected_item_id) { :wp_child }

    it "marks the ancestor item as the current page" do
      expect(rendered_component).to have_link("Work packages", current: "page")
    end
  end

  context "with descend names" do
    let(:descend_names) { [:wp] }

    it "renders a descend button only for those items" do
      expect(rendered_component).to have_button(accessible_name: "Open Work packages sub-menu") do |button|
        button["data-action"] == "menus--main#descend" && button["data-menus--main-name-param"] == "wp"
      end
      expect(rendered_component).to have_no_button(accessible_name: "Open Overview sub-menu")
    end

    it "opens the descend tooltip beside the arrow" do
      expect(rendered_component).to have_element "tool-tip", text: "Open Work packages sub-menu",
                                                             "data-direction": "e", visible: :all
    end
  end

  context "with registered html options" do
    let(:gantt) do
      menu_item(:gantt, caption: "Gantt charts",
                        html: { id: "main-menu-gantt", title: "Timeline", data: { turbo: false }, accesskey: "g" })
    end
    let(:entries) { [entry(gantt)] }

    it "keeps them on the anchor" do
      expect(rendered_component).to have_css(
        "a#main-menu-gantt.gantt-menu-item[title=Timeline][data-turbo=false][accesskey=g]", text: "Gantt charts"
      )
    end
  end

  context "with registered html options without an id" do
    let(:entries) { [entry(menu_item(:news, caption: "News", html: { accesskey: "n" }))] }

    it "keeps the generated item id and adds no title" do
      expect(rendered_component).to have_css("a.news-menu-item[accesskey=n][id]", text: "News")
      expect(rendered_component).to have_no_css("a[id='']")
      expect(rendered_component).to have_no_css("a[title]")
    end
  end

  context "with an external link" do
    let(:icon_after) { "link-external" }
    let(:entries) { [entry(menu_item(:help, caption: "Help", icon_after:))] }

    it "opens it in a new tab" do
      expect(rendered_component).to have_link("Help") do |link|
        link["target"] == "_blank" && link["data-allow-external-link"] == "true"
      end
      expect(rendered_component).to have_octicon(:"link-external")
    end

    context "when the icon is registered as a Symbol" do
      let(:icon_after) { :"link-external" }

      it "still opens it in a new tab" do
        expect(rendered_component).to have_link("Help") { |link| link["target"] == "_blank" }
      end
    end
  end

  context "with a missing enterprise feature" do
    let(:entries) { [entry(menu_item(:boards, caption: "Boards", enterprise_feature: :board_view))] }

    it "renders the enterprise icon right after the label text" do
      expect(rendered_component).to have_link("Boards") { |link|
        link.has_selector?(:image, "Enterprise edition")
      }
      expect(rendered_component).to have_css(".ActionListItem-label", text: "Boards") { |label|
        label.has_selector?(:octicon, :"op-enterprise-addons")
      }
      expect(rendered_component).to have_no_css(".ActionListItem-visual--trailing")
    end
  end

  context "with an English-only caption, a badge and a missing enterprise feature in another locale" do
    let(:entries) do
      [entry(menu_item(:untranslated_thing, caption: "Thing", badge: :label_new, enterprise_feature: :board_view))]
    end

    around { |example| I18n.with_locale(:de) { example.run } }

    it "marks only the caption as English" do
      expect(rendered_component).to have_element(lang: "en", text: "Thing", exact_text: true)
      expect(rendered_component).to have_no_element(lang: "en", text: I18n.t(:label_new, locale: :de))
      expect(rendered_component).to have_no_css("[lang='en'] svg")
    end
  end

  context "with a badge" do
    let(:entries) { [entry(menu_item(:bcf, caption: "BCF", badge: :label_new))] }

    it "renders the badge right after the label text" do
      expect(rendered_component).to have_css(".ActionListItem-label", text: "BCF") { |label|
        label.has_css?(".Label", text: I18n.t(:label_new))
      }
      expect(rendered_component).to have_css(".ActionListItem-label") { |label|
        label.text(normalize_ws: true) == "BCF #{I18n.t(:label_new)}"
      }
      expect(rendered_component).to have_no_css(".ActionListItem-visual--trailing")
    end
  end

  context "with system arguments" do
    let(:system_arguments) { { data: { menus__main_target: "root" }, hidden: true, classes: "extra" } }

    it "applies them to the list" do
      expect(rendered_component).to have_element(
        :div, visible: :all, class: %w[op-sidebar-nav-list extra], "data-menus--main-target": "root", hidden: true
      )
    end
  end

  context "with a partial node" do
    let(:entries) { [entry(overview), entry(menu_item(:sidebar, partial: "some/partial"))] }

    it "skips it" do
      expect(rendered_component).to have_css("li", count: 1)
    end
  end

  context "with only partial nodes" do
    let(:entries) { [entry(menu_item(:sidebar, partial: "some/partial"))] }

    it "renders nothing" do
      expect(rendered_component).to have_no_css(".op-sidebar-nav-list", visible: :all)
    end
  end

  context "without entries" do
    let(:entries) { [] }

    it "renders nothing" do
      expect(rendered_component).to have_no_css(".op-sidebar-nav-list", visible: :all)
    end
  end
end
