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

RSpec.describe Workflows::UpdateService, "integration", type: :model do
  shared_let(:admin) { create(:admin) }
  shared_let(:role) { create(:project_role) }
  shared_let(:new_status) { create(:status) }
  shared_let(:in_progress) { create(:status) }
  shared_let(:workflow) { create(:named_workflow, default_status: new_status) }

  before do
    create(:status_transition, workflow:, role:, old_status: new_status, new_status: in_progress)
    create(:status_transition, workflow:, role:, old_status: new_status, new_status: new_status)
  end

  def self_transition?(status)
    workflow.status_transitions.exists?(role:, old_status: status, new_status: status)
  end

  context "when changing the default status" do
    subject(:update_workflow) { described_class.new(user: admin, model: workflow).call(default_status_id: in_progress.id) }

    it "lets the roles stay in the new default status" do
      expect { update_workflow }.to change { self_transition?(in_progress) }.from(false).to(true)
    end

    it "keeps the previous default's self-transition" do
      expect { update_workflow }.not_to change { self_transition?(new_status) }.from(true)
    end
  end
end
