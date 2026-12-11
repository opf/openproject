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
require Rails.root.join("db/migrate/20261211100000_require_workflow_default_status.rb")
require Rails.root.join("db/migrate/20261211110000_remove_is_default_from_statuses.rb")

RSpec.describe RequireWorkflowDefaultStatus, type: :model do
  subject(:migrate) do
    ActiveRecord::Migration.suppress_messages { described_class.new.up }
    Workflow.reset_column_information
  end

  shared_let(:read_only) { create(:status, is_readonly: true, position: 1) }
  shared_let(:backlog) { create(:status, position: 2) }
  shared_let(:in_progress) { create(:status, position: 3) }
  shared_let(:chosen) { create(:named_workflow, default_status: in_progress) }
  shared_let(:unset) { create(:named_workflow, default_status: in_progress) }

  before do
    ActiveRecord::Migration.suppress_messages do
      # It reads the global default flag, which a later migration drops.
      RemoveIsDefaultFromStatuses.new.down
      described_class.new.down
    end
    ActiveRecord::Base.connection.execute("UPDATE statuses SET is_default = FALSE")
    Workflow.reset_column_information
    unset.update_column(:default_status_id, nil)
  end

  after do
    Workflow.reset_column_information
    Status.reset_column_information
  end

  def default_of(workflow) = workflow.reload.default_status

  it "keeps the default status a workflow already has" do
    expect { migrate }.not_to change { default_of(chosen) }
  end

  context "with a global default status" do
    before { ActiveRecord::Base.connection.execute("UPDATE statuses SET is_default = TRUE WHERE id = #{in_progress.id}") }

    it "gives it to the workflows without one" do
      expect { migrate }.to change { default_of(unset) }.from(nil).to(in_progress)
    end
  end

  context "without a global default status" do
    it "gives the workflows without one the first status that is not read-only" do
      expect { migrate }.to change { default_of(unset) }.from(nil).to(backlog)
    end
  end

  context "with only read-only statuses" do
    before { ActiveRecord::Base.connection.execute("UPDATE statuses SET is_readonly = TRUE") }

    it "gives the workflows without one the first status" do
      expect { migrate }.to change { default_of(unset) }.from(nil).to(read_only)
    end
  end

  context "without any status" do
    before do
      ActiveRecord::Base.connection.execute(<<~SQL.squish)
        UPDATE workflows SET default_status_id = NULL;
        DELETE FROM workflows_status_transitions;
        DELETE FROM statuses
      SQL
    end

    it "creates one for the workflows to start in" do
      migrate

      expect(default_of(unset)).to have_attributes(name: "New", is_readonly: false)
    end
  end

  it "requires a default status from then on" do
    migrate

    expect { unset.update_column(:default_status_id, nil) }.to raise_error(ActiveRecord::NotNullViolation)
  end
end
