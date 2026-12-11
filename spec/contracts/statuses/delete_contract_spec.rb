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
require "contracts/shared/model_contract_shared_context"

RSpec.describe Statuses::DeleteContract do
  include_context "ModelContract shared context"

  subject(:contract) { described_class.new(status, current_user) }

  let(:current_user) { build_stubbed(:admin) }
  # Created first, so the workflows factories create start in it rather than in the status deleted.
  let!(:workflow_default) { create(:status) }
  let(:status) { create(:status) }

  it_behaves_like "contract is valid for active admins and invalid for regular users"

  context "for a status only workflow transitions use" do
    before { create(:status_transition, old_status: status) }

    it "is valid, since the transitions go with the status" do
      expect_contract_valid
    end
  end

  context "for a status created as the default one" do
    let(:status) { create(:default_status) }

    it "is valid, since only workflows name a default status" do
      expect_contract_valid
    end
  end

  context "when work packages use it" do
    before { create_list(:work_package, 2, status:) }

    it "counts them" do
      expect_contract_invalid(base: :in_use_by_work_packages)
      expect(contract.errors.full_messages).to include("2 work packages still use it.")
    end
  end

  context "when work packages use it in active and archived projects" do
    before do
      create(:work_package, status:)
      create(:work_package, status:, project: create(:project, active: false))
    end

    it "points out the archived project to reactivate first" do
      expect_contract_invalid(base: %i[in_use_by_work_packages in_archived_projects])
      expect(contract.errors.full_messages)
        .to include("1 archived project has to be reactivated.")
    end
  end

  context "when workflows use it as their default" do
    before { create_list(:named_workflow, 2, default_status: status) }

    it "counts them" do
      expect_contract_invalid(base: :default_of_workflows)
      expect(contract.errors.full_messages).to contain_exactly("2 workflows use it as their default status.")
    end
  end
end
