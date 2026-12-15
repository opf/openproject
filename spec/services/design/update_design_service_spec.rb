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

RSpec.describe Design::UpdateDesignService do
  subject(:result) { described_class.new(params).call }

  let!(:accent_color) { create(:design_color, variable: "accent-color", hexcode: "#111111") }
  let!(:header_color) { create(:design_color, variable: "header-bg-color", hexcode: "#222222") }

  let(:hexcodes) { DesignColor.pluck(:variable, :hexcode).to_h }

  context "with colors" do
    let(:params) do
      {
        colors: {
          "accent-color" => "#333333",
          "header-bg-color" => "",
          "main-menu-bg-color" => "#444444"
        }
      }
    end

    it "is a success" do
      expect(result).to be_success
    end

    it "updates changed colors, destroys blank ones and creates missing ones" do
      result

      expect(hexcodes).to eq("accent-color" => "#333333", "main-menu-bg-color" => "#444444")
    end
  end

  context "with an invalid hexcode" do
    let(:params) do
      {
        colors: {
          "accent-color" => "#333333",
          "header-bg-color" => "not a color"
        }
      }
    end

    it "is a failure" do
      expect(result).to be_failure
    end

    it "changes no color" do
      result

      expect(hexcodes).to eq("accent-color" => "#111111", "header-bg-color" => "#222222")
    end
  end

  context "with colors that are not part of the params" do
    let(:params) { { colors: { "accent-color" => "#333333" } } }

    it "leaves them untouched" do
      result

      expect(hexcodes).to eq("accent-color" => "#333333", "header-bg-color" => "#222222")
    end
  end

  context "with a theme" do
    let(:params) { { theme: "OpenProject Gray", colors: { "accent-color" => "#333333" } } }

    it "replaces all colors with the given ones" do
      result

      expect(hexcodes).to eq("accent-color" => "#333333")
    end
  end
end
