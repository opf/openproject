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

RSpec.describe OpPrimer::TableHeaderCellComponent, type: :component do
  let(:arguments) { { caption: "Name" } }
  let(:content) { nil }

  subject(:rendered) do
    if content
      render_inline(described_class.new(**arguments)) { content }
    else
      render_inline(described_class.new(**arguments))
    end
    page
  end

  context "with a href" do
    let(:arguments) do
      { caption: "Name", href: "/projects?sort=name", link_arguments: { title: "Sort by name", data: { turbo_stream: true } } }
    end

    it "renders the sort link as the header's action, wrapping its unpadded content" do
      expect(rendered).to have_css(
        "th.table-header-cell > a.table-header-cell--action[href='/projects?sort=name']" \
        "[title='Sort by name'][data-turbo-stream='true']"
      )
      expect(rendered).to have_no_css("a[rel], a[target]")
      expect(rendered).to have_css("a > .table-header-cell--content.table-header-cell--content_no-padding",
                                   exact_text: "Name", normalize_ws: true)
      expect(rendered).to have_no_css(".table-header-cell--action_no-padding")
    end

    context "with link arguments for the component's own attributes" do
      let(:arguments) do
        { caption: "Name", href: "/projects?sort=name",
          link_arguments: { href: "/elsewhere", class: "extra", target: "_self" } }
      end

      it "keeps the sort href and action class, and lets the other attributes through" do
        expect(rendered).to have_css(
          "th > a.table-header-cell--action.extra[href='/projects?sort=name'][target='_self']"
        )
      end
    end

    context "with content" do
      let(:content) { "Custom content" }

      it "raises an error, as the content could nest interactive elements in the link" do
        expect { rendered }.to raise_error(ArgumentError)
      end
    end
  end

  context "without a href" do
    context "with link arguments" do
      let(:arguments) { { caption: "Name", link_arguments: { title: "Sort by name" } } }

      it "raises an error, as there is no link to apply them to" do
        expect { rendered }.to raise_error(ArgumentError)
      end
    end

    it "renders a static header" do
      expect(rendered).to have_css("th.table-header-cell > .table-header-cell--content",
                                   exact_text: "Name", normalize_ws: true)
      expect(rendered).to have_no_css(".table-header-cell--content_no-padding")
      expect(rendered).to have_no_link
    end
  end

  context "when not sorted by the column" do
    it "renders neither a sort indicator nor aria-sort" do
      expect(rendered).to have_no_css(".table-header-cell--sort-indicator")
      expect(rendered).to have_no_css("th[aria-sort]")
    end
  end

  %i[asc desc].each do |order|
    context "when sorted #{order} by the column" do
      let(:arguments) { { caption: "Name", href: "/projects", order: } }

      it "adds the sort indicator and aria-sort" do
        expect(rendered).to have_octicon(:"sort-#{order}")
        expect(rendered).to have_css("th[aria-sort='#{order == :asc ? 'ascending' : 'descending'}']")
      end
    end
  end

  context "with an order given as a string" do
    let(:arguments) { { caption: "Name", order: "desc" } }

    it "accepts it" do
      expect(rendered).to have_css("th[aria-sort='descending']")
    end
  end

  context "with an invalid order" do
    let(:arguments) { { caption: "Name", order: :sideways } }

    it "raises an error" do
      expect { rendered }.to raise_error(ArgumentError)
    end
  end

  context "with content" do
    let(:arguments) { { caption: "Name", order: :asc } }
    let(:content) { "Custom content" }

    it "renders the content directly in place of the caption and the sort indicator" do
      expect(rendered).to have_css("th.table-header-cell > .table-header-cell--content",
                                   exact_text: "Custom content", normalize_ws: true)
      expect(rendered).to have_no_octicon(:"sort-asc")
    end
  end

  context "with an icon" do
    let(:arguments) { { caption: "Hierarchy", icon: :"op-hierarchy", href: "/projects?sort=lft", order: :asc } }

    it "shows the icon in place of the caption, keeping the caption as the accessible name" do
      expect(rendered).to have_css("th[aria-label='Hierarchy'][aria-sort='ascending'] > a.table-header-cell--action")
      expect(rendered).to have_octicon(:"op-hierarchy")
      expect(rendered).to have_css(".sr-only", exact_text: "Hierarchy")
      expect(rendered).to have_no_css(".table-header-cell--sort-indicator")
    end

    it "uses the icon only layout" do
      expect(rendered).to have_css(".table-header-cell--action.table-header-cell--action_no-padding")
      expect(rendered).to have_css(".table-header-cell--content.table-header-cell--content_icon-only")
    end

    context "with content" do
      let(:arguments) { { caption: "Hierarchy", icon: :"op-hierarchy" } }
      let(:content) { "Custom content" }

      it "raises an error" do
        expect { rendered }.to raise_error(ArgumentError)
      end
    end
  end

  context "with padded: false" do
    let(:arguments) { { caption: "Name", padded: false } }

    it "removes the content's padding without the other icon only classes" do
      expect(rendered).to have_css(".table-header-cell--content.table-header-cell--content_no-padding")
      expect(rendered).to have_no_css(".table-header-cell--content_icon-only")
    end
  end

  context "with icon_only and padded: true" do
    let(:arguments) { { caption: "Favorite", icon_only: true, padded: true } }

    it "keeps the content's padding" do
      expect(rendered).to have_no_css(".table-header-cell--content_no-padding")
      expect(rendered).to have_css(".table-header-cell--content_icon-only")
    end
  end

  context "with icon_only" do
    let(:arguments) { { caption: "Favorite", icon_only: true } }

    it "adds the icon only classes" do
      expect(rendered).to have_css(".table-header-cell--content.table-header-cell--content_no-padding")
      expect(rendered).to have_css(
        ".table-header-cell--content.table-header-cell--content_icon-only"
      )
    end
  end

  context "with a caption" do
    it "uses it as the th tag's accessible name" do
      expect(rendered).to have_css("th[aria-label='Name']")
    end
  end

  context "without a caption" do
    let(:arguments) { {} }
    let(:content) { "#" }

    it "leaves the th tag's accessible name to its content" do
      expect(rendered).to have_no_css("th[aria-label]")
    end
  end

  context "with additional arguments" do
    let(:arguments) { { caption: "Name", title: "Sort by name", "aria-label": "Role name", class: "-max" } }

    it "passes them to the th tag, overriding the default accessible name" do
      expect(rendered).to have_css("th.table-header-cell.-max[title='Sort by name'][aria-label='Role name']")
    end
  end
end
