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

RSpec.describe Webhooks::Outgoing::Deliveries::TableComponent, type: :component do
  context "with no deliveries" do
    subject(:rendered_component) { render_inline described_class.new(rows: []) }

    it_behaves_like "rendering Blank Slate",
                    heading: "No deliveries have been made for this webhook in the past days.",
                    icon: :history
  end

  context "with deliveries" do
    subject(:rendered_component) { render_inline described_class.new(rows: deliveries) }

    let(:deliveries) { create_list(:webhook_log, 2) }

    it_behaves_like "rendering Border Box Grid heading", text: "ID"
    it_behaves_like "rendering Border Box Grid heading", text: "Event name"
    it_behaves_like "rendering Border Box Grid heading", text: "Delivery time"
    it_behaves_like "rendering Border Box Grid heading", text: "Response code"
    it_behaves_like "rendering Border Box Grid heading", text: "Response"
    it_behaves_like "rendering Border Box Grid mobile heading", text: "Recent deliveries"
    it_behaves_like "rendering Border Box Grid rows", row_count: 2, col_count: 5

    it "renders one row per delivery" do
      deliveries.each do |delivery|
        expect(rendered_component).to have_test_selector("webhook-delivery-row-#{delivery.id}")
      end
    end
  end

  it "escapes response body html" do
    delivery = create(:webhook_log, response_body: "Hello <b>world<b/>!")
    render_inline described_class.new(rows: [delivery])

    expect(page).to have_test_selector("webhook-delivery-response-body", text: delivery.response_body)
  end

  it "escapes response headers html" do
    header_name = "x_header_<b>evil</b>_name"
    header_value = "header <b>evil</b> value"
    delivery = create(:webhook_log, response_headers: { header_name => header_value })
    render_inline described_class.new(rows: [delivery])

    response_headers_node = page.find(:test_id, "webhook-delivery-response-headers")
    aggregate_failures do
      expect(response_headers_node).to have_no_css("b", text: "evil")
      expect(response_headers_node.text).to include(header_name)
      expect(response_headers_node.text).to include(header_value)
    end
  end
end
