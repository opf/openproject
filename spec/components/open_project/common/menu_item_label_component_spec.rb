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

RSpec.describe OpenProject::Common::MenuItemLabelComponent, type: :component do
  let(:arguments) { {} }
  let(:component) { described_class.new(caption: "Shared", **arguments) }

  subject(:rendered) do
    render_inline(component)
    page
  end

  context "with a plain caption" do
    let(:arguments) { { lang: :en } }

    it "renders nothing and hands the caption to the list item instead" do
      expect(rendered.text).to be_empty
      expect(component.item_arguments).to eq(label: "Shared", label_arguments: { lang: :en })
    end
  end

  context "with a plain caption in the page language" do
    it "passes no language" do
      expect(component.item_arguments).to eq(label: "Shared", label_arguments: {})
    end
  end

  context "with an Enterprise icon" do
    let(:arguments) { { enterprise: true } }

    it "renders the labeled icon after the caption, separated by a space" do
      expect(component.item_arguments).to eq(label_arguments: { display: :flex, align_items: :center })
      expect(rendered).to have_octicon(:"op-enterprise-addons", aria: { label: "Enterprise edition" })
      expect(rendered.native.to_html.gsub(/<!--.*?-->/m, "")).to match(%r{Shared(\s*</span>)+\s+<svg})
    end
  end

  context "when favorited" do
    let(:arguments) { { favorited: true } }

    it "renders the labeled star after the caption" do
      expect(rendered).to have_text("Shared")
      expect(rendered).to have_octicon(:"star-fill", aria: { label: "Favorite" })
    end
  end

  context "with an English caption, a badge and an Enterprise icon" do
    let(:arguments) { { lang: :en, badge: :label_new, enterprise: true } }

    around { |example| I18n.with_locale(:de) { example.run } }

    it "marks only the caption as English" do
      expect(rendered).to have_element(lang: "en", text: "Shared", exact_text: true, normalize_ws: true)
      expect(rendered).to have_primer_label(I18n.t(:label_new, locale: :de))
      expect(rendered).to have_no_css("[lang='en'] svg, [lang='en'] .Label")
    end
  end
end
