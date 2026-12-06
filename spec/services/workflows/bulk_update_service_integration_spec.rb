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

RSpec.describe Workflows::BulkUpdateService, "integration", type: :model do
  let(:workflow) do
    create(:type).default_variant.workflow
  end
  let(:role) do
    create(:project_role)
  end
  let(:status1) do
    create(:status)
  end
  let(:status2) do
    create(:status)
  end
  let(:status3) do
    create(:status)
  end
  let(:status4) do
    create(:status)
  end
  let(:status5) do
    create(:status)
  end

  let(:instance) do
    described_class.new(role:, workflow:, tab:)
  end

  describe "the default status" do
    let(:default) { create(:status) }
    let(:workflow) { create(:named_workflow, default_status: default) }

    def default_transition_for(role)
      Workflows::StatusTransition.where(workflow:, role:, old_status: default, new_status: default,
                                        author: false, assignee: false)
    end

    subject(:save_matrix) { described_class.new(role:, workflow:, tab: "always").call(matrix) }

    context "for a role saving its transitions" do
      let(:matrix) { { status1.id.to_s => { status2.id.to_s => "1" } } }

      it "stays reachable from itself" do
        expect { save_matrix }.to change { default_transition_for(role).exists? }.from(false).to(true)
      end
    end

    context "when the submitted matrix leaves it out of a role with transitions on another tab" do
      let(:matrix) { {} }

      before { create(:status_transition, workflow:, role:, old_status: status1, new_status: status2, author: true) }

      it "stays reachable from itself" do
        expect { save_matrix }.to change { default_transition_for(role).exists? }.from(false).to(true)
      end
    end

    context "for a role left without any transition" do
      let(:matrix) { {} }

      it "is not added" do
        expect { save_matrix }.not_to change { Workflows::StatusTransition.where(workflow:, role:).count }.from(0)
      end
    end
  end

  describe "#call" do
    let(:params) { {} }

    subject do
      instance.call(params)
    end

    context "with status transitions for everybody" do
      let(:tab) { "always" }
      let(:params) do
        {
          status4.id => { status5.id => ["always"] },
          status3.id => { status1.id => ["always"], status2.id => ["always"] }
        }
      end

      it "sets the workflows" do
        subject

        expect(Workflows::StatusTransition.where(workflow_id: workflow.id, role_id: role.id).count)
          .to be 3

        expect(Workflows::StatusTransition.where(role_id: role.id,
                                                 workflow_id: workflow.id,
                                                 old_status_id: status3.id,
                                                 new_status_id: status2.id).first).not_to be_nil
        expect(Workflows::StatusTransition.where(role_id: role.id,
                                                 workflow_id: workflow.id,
                                                 old_status_id: status5.id,
                                                 new_status_id: status4.id).first).to be_nil
      end
    end

    context "with additional author transitions" do
      let(:tab) { "author" }
      let(:params) do
        {
          status3.id => { status1.id => ["author"] }
        }
      end

      it "sets the workflows" do
        subject

        expect(Workflows::StatusTransition.where(workflow_id: workflow.id, role_id: role.id).count)
          .to be 1

        w = Workflows::StatusTransition.where(role_id: role.id, workflow_id: workflow.id, old_status_id: status3.id,
                                              new_status_id: status1.id).first
        assert w.author
        assert !w.assignee
      end
    end

    context "with additional assignee transitions" do
      let(:tab) { "assignee" }
      let(:params) do
        {
          status3.id => { status2.id => ["assignee"] }
        }
      end

      it "sets the workflows" do
        subject

        expect(Workflows::StatusTransition.where(workflow_id: workflow.id, role_id: role.id).count)
          .to be 1

        w = Workflows::StatusTransition.where(role_id: role.id, workflow_id: workflow.id, old_status_id: status3.id,
                                              new_status_id: status2.id).first
        assert !w.author
        assert w.assignee
      end
    end

    context "without transitions" do
      let(:tab) { "always" }
      let(:params) do
        {}
      end

      before do
        Workflows::StatusTransition.create!(role_id: role.id, workflow_id: workflow.id, old_status_id: status3.id,
                                            new_status_id: status2.id)
      end

      it "clears all workflows" do
        subject

        expect(Workflows::StatusTransition.where(workflow_id: workflow.id, role_id: role.id).count)
          .to be 0
      end
    end

    context "with no params" do
      let(:tab) { "always" }
      let(:params) do
        nil
      end

      before do
        Workflows::StatusTransition.create!(role_id: role.id, workflow_id: workflow.id, old_status_id: status3.id,
                                            new_status_id: status2.id)
      end

      it "clears all workflows" do
        subject

        expect(Workflows::StatusTransition.where(workflow_id: workflow.id, role_id: role.id).count)
          .to be 0
      end
    end
  end
end
