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

RSpec.describe Workflows::UpdateContract do
  shared_let(:admin) { create(:admin) }
  shared_let(:workflow) { create(:named_workflow, default_status: create(:status)) }

  subject(:contract) { described_class.new(workflow, admin) }

  context "with a default status that does not exist" do
    before { workflow.default_status_id = 0 }

    it "refuses it" do
      expect(contract.validate).to be(false)
      expect(contract.errors.symbols_for(:default_status_id)).to include(:does_not_exist)
    end
  end

  context "when clearing the default status" do
    before { workflow.default_status_id = nil }

    it "refuses it" do
      expect(contract.validate).to be(false)
      expect(contract.errors.symbols_for(:default_status_id)).to include(:blank)
    end
  end

  context "when renaming a workflow that never had a default status" do
    before do
      workflow.update_column(:default_status_id, nil)
      workflow.name = "Renamed flow"
    end

    it "accepts it" do
      expect(contract.validate).to be(true)
    end
  end
end
