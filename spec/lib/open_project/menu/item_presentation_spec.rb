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

RSpec.describe OpenProject::Menu::ItemPresentation, type: :component do
  def menu_item(name, url = "/#{name}", **options)
    Redmine::MenuManager::MenuItem.new(name, url, options)
  end

  def entry(node, target: node)
    OpenProject::Menu::Entry.new(node:, target:, href: "/#{target.name}", children: [], descendant_names: [])
  end

  let(:node) { menu_item(:news, caption: "News") }
  let(:presentation) { described_class.new(entry(node)) }

  describe "#arguments" do
    subject(:arguments) { presentation.arguments }

    it "takes the href from the entry and hands a plain caption to the list item" do
      expect(arguments[:href]).to eq("/news")
      expect(arguments[:label].item_arguments).to include(label: "News")
    end

    it "links to the entry target" do
      arguments = described_class.new(entry(node, target: menu_item(:child))).arguments

      expect(arguments[:href]).to eq("/child")
    end

    it "puts the generated item class on the link" do
      expect(arguments[:content_arguments][:classes]).to eq("news-menu-item")
    end

    context "with registered html options" do
      let(:node) do
        menu_item(:gantt, caption: "Gantt",
                          html: { id: "main-menu-gantt", accesskey: "g", title: "Charts", data: { turbo: false } })
      end

      it "hoists the id onto the item and passes the rest to the link" do
        expect(arguments[:id]).to eq("main-menu-gantt")
        expect(arguments[:content_arguments]).to include(accesskey: "g", title: "Charts", data: { turbo: false })
        expect(arguments[:content_arguments]).not_to have_key(:id)
      end
    end

    context "with registered item classes" do
      let(:node) { menu_item(:revit_add_in, caption: "Revit", html: { id: "revit-entry", classes: "d-none" }) }

      it "puts them on the item and keeps the generated class on the link" do
        expect(arguments).to include(id: "revit-entry", classes: "d-none")
        expect(arguments[:content_arguments]).to include(classes: "revit-add-in-menu-item")
        expect(arguments[:content_arguments]).not_to have_key(:id)
      end
    end

    context "with an external link icon" do
      let(:node) { menu_item(:storage, "https://example.com", caption: "Storage", icon_after: "link-external") }

      it "opens the link in a new tab and allows the external link" do
        expect(arguments[:content_arguments]).to include(target: "_blank", data: { allow_external_link: true })
      end
    end

    context "with a project-dependent caption" do
      let(:project) { build_stubbed(:project, name: "Demo") }
      let(:node) { menu_item(:overview, caption: ->(project) { "About #{project.name}" }) }

      it "passes the project to the caption" do
        label = described_class.new(entry(node), project:).arguments[:label]

        expect(label.item_arguments).to include(label: "About Demo")
      end
    end
  end

  describe "rendered in a list" do
    let(:list_component) do
      Class.new(ApplicationComponent) do
        include OpenProject::Common::MenuItemBuilder

        def self.name = "ItemPresentationListComponent"

        def initialize(list:, presentation:)
          super()
          @list = list
          @presentation = presentation
        end

        def before_render
          add_list_item(@list, **@presentation.arguments) { @presentation.add_trailing_visual(it) }
        end

        def call = render(@list)
      end
    end

    shared_examples "a list rendering the item" do
      context "with an icon" do
        let(:node) { menu_item(:news, caption: "News", icon: "megaphone") }

        it "renders it as the leading visual" do
          expect(rendered.find_link("News", visible: :all)).to have_octicon(:megaphone, visible: :all)
        end
      end

      context "with a missing enterprise feature" do
        let(:node) { menu_item(:boards, caption: "Boards", enterprise_feature: "board_view") }

        it "marks the label with a named enterprise icon" do
          expect(rendered.find_link("Boards", visible: :all))
            .to have_css("svg[role='img'][aria-label='Enterprise edition']", visible: :all)
        end
      end

      context "with a trailing icon" do
        let(:node) { menu_item(:storage, caption: "Storage", icon_after: "link-external") }

        it "renders it as the trailing visual" do
          expect(rendered).to have_octicon(:"link-external", visible: :all)
        end
      end

      context "with a badge" do
        let(:node) { menu_item(:testing, caption: "Testing", badge: "label_me") }

        it "renders it after the caption" do
          expect(rendered).to have_primer_label("me", visible: :all)
        end
      end
    end

    def render_list(list)
      render_inline(list_component.new(list:, presentation:))
      page
    end

    context "in a NavList" do
      subject(:rendered) { render_list(Primer::Beta::NavList.new(aria: { label: "List" })) }

      it_behaves_like "a list rendering the item"
    end

    context "in an ActionList" do
      subject(:rendered) { render_list(Primer::Alpha::ActionList.new(aria: { label: "List" })) }

      it_behaves_like "a list rendering the item"
    end
  end
end
