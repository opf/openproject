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

RSpec.describe ITSM::OutboundEmails::RecipientsComponent, type: :component do
  subject(:rendered_component) do
    render_inline(described_class.new(to_addresses:, cc_addresses:, requester_email: "requester@customer.example",
                                      requester_name:))
  end

  let(:to_addresses) { ["requester@customer.example"] }
  let(:cc_addresses) { ["colleague@customer.example", "boss@customer.example"] }
  let(:requester_name) { "Max Mustermann" }

  it "names the requester and lists the recipients" do
    rendered_component

    expect(page).to have_test_selector("op-itsm-recipients-requester",
                                       text: "Requester: Max Mustermann (requester@customer.example)")
    expect(page).to have_test_selector("op-itsm-recipients-cc",
                                       text: "CC: colleague@customer.example, boss@customer.example")
  end

  context "when the requester's name isn't known" do
    let(:requester_name) { nil }

    it "shows the address only" do
      rendered_component

      expect(page).to have_test_selector("op-itsm-recipients-requester", text: "Requester: requester@customer.example")
    end
  end

  context "when the email went to someone other than the requester" do
    let(:to_addresses) { ["other@customer.example"] }

    it "shows the address without the requester's name" do
      rendered_component

      expect(page).to have_test_selector("op-itsm-recipients-requester", text: "Requester: other@customer.example")
    end
  end

  context "without recipients" do
    let(:cc_addresses) { [] }

    it "shows the requester only" do
      rendered_component

      expect(page).to have_test_selector("op-itsm-recipients-requester")
      expect(page).to have_no_test_selector("op-itsm-recipients-cc")
    end
  end

  context "without any address" do
    let(:to_addresses) { [] }
    let(:cc_addresses) { [] }

    it "renders nothing" do
      expect(rendered_component.to_html).to be_empty
    end
  end
end
