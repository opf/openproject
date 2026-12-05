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

RSpec.describe OpenProject::Common::SubmenuComponent::LabelComponent, type: :component do
  subject(:rendered) do
    menu_item = OpenProject::Menu::SubmenuItem.new(title: "Shared", href: "/shared", selected: false, **flags)
    render_inline(described_class.new(menu_item:))
    page
  end

  context "without flags" do
    let(:flags) { {} }

    it "renders only the title" do
      expect(rendered).to have_text("Shared", exact: true)
      expect(rendered).to have_no_octicon
    end
  end

  context "with an Enterprise icon" do
    let(:flags) { { show_enterprise_icon: true } }

    it "renders the labeled Enterprise icon after the title" do
      expect(rendered).to have_text("Shared")
      expect(rendered).to have_octicon("op-enterprise-addons", aria: { label: "Enterprise edition" })
      expect(rendered).to have_no_octicon("star-fill")
    end

    it "keeps a space between the title and the icon for the accessible name" do
      expect(rendered.native.to_html.gsub(/<!--.*?-->/m, "")).to match(/Shared\s+<svg/)
    end
  end

  context "when favorited" do
    let(:flags) { { favorited: true } }

    it "renders the labeled star after the title" do
      expect(rendered).to have_octicon("star-fill", aria: { label: "Favorite" })
      expect(rendered).to have_no_octicon("op-enterprise-addons")
    end
  end
end
