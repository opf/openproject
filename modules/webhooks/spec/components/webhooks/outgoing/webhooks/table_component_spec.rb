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

RSpec.describe Webhooks::Outgoing::Webhooks::TableComponent, type: :component do
  subject(:rendered_component) do
    render_inline(described_class.new(rows: webhooks))
  end

  context "with no webhooks" do
    let(:webhooks) { [] }

    it_behaves_like "rendering Blank Slate", heading: "No webhooks have been defined yet.", icon: :webhook
  end

  context "with webhooks" do
    let(:webhooks) { create_list(:webhook, 2) }

    it_behaves_like "rendering Border Box Grid heading", text: "Name"
    it_behaves_like "rendering Border Box Grid heading", text: "Active"
    it_behaves_like "rendering Border Box Grid heading", text: "Enabled projects"
    it_behaves_like "rendering Border Box Grid heading", text: "Events"
    it_behaves_like "rendering Border Box Grid mobile heading", text: "Webhooks"
    it_behaves_like "rendering Border Box Grid rows", row_count: 2, col_count: 4

    it "does not render a description column" do
      expect(rendered_component).to have_no_selector(:columnheader, "Description")
    end

    it "renders one row per webhook" do
      webhooks.each do |webhook|
        expect(rendered_component).to have_test_selector("webhook-row-#{webhook.id}")
      end
    end
  end
end
