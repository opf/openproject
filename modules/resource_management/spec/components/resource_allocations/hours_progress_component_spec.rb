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

RSpec.describe ResourceAllocations::HoursProgressComponent, type: :component do
  let(:value_hours) { 24 }
  let(:total_hours) { 40 }
  let(:title) { nil }

  subject(:rendered) do
    render_inline(described_class.new(value_hours:, total_hours:, title:))
    page
  end

  context "when below the total" do
    it "renders the hours, the percentage and a proportional accent bar" do
      expect(rendered).to have_text("24h / 40h")
      expect(rendered).to have_text("60%")
      expect(rendered).to have_css(".Progress-item.color-bg-accent-emphasis[style*='width: 60%']")
    end

    it "labels the bar with the percentage for screen readers" do
      expect(rendered).to have_css(".Progress-item[aria-label='60%']")
    end
  end

  context "when exactly at the total" do
    let(:value_hours) { 40 }

    it "renders a full success bar" do
      expect(rendered).to have_text("100%")
      expect(rendered).to have_css(".Progress-item.color-bg-success-emphasis[style*='width: 100%']")
    end
  end

  context "when above the total" do
    let(:value_hours) { 52 }

    it "renders a danger bar capped at 100% while the label shows the real percentage" do
      expect(rendered).to have_text("52h / 40h")
      expect(rendered).to have_text("130%")
      expect(rendered).to have_css(".Progress-item.color-bg-danger-emphasis[style*='width: 100%']")
    end
  end

  context "with fractional hours" do
    let(:value_hours) { 7.5 }

    it "shows one decimal and strips insignificant zeros" do
      expect(rendered).to have_text("7.5h / 40h")
    end
  end

  context "with a title" do
    let(:title) { "Utilization" }

    it "renders the title" do
      expect(rendered).to have_text("Utilization")
    end
  end
end
