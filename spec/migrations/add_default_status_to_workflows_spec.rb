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
require Rails.root.join("db/migrate/20261201100000_add_default_status_to_workflows.rb")

RSpec.describe AddDefaultStatusToWorkflows, type: :model do
  subject(:migrate) do
    ActiveRecord::Migration.suppress_messages { described_class.new.up }
    Workflow.reset_column_information
  end

  shared_let(:global_default) { create(:default_status) }
  shared_let(:other_status) { create(:status) }
  shared_let(:role) { create(:project_role) }
  shared_let(:configured) { create(:named_workflow) }
  shared_let(:empty) { create(:named_workflow) }

  before do
    create(:status_transition, workflow: configured, role:, old_status: global_default, new_status: other_status)
    ActiveRecord::Migration.suppress_messages { described_class.new.down }
    Workflow.reset_column_information
  end

  after { Workflow.reset_column_information }

  it "makes the global default status every workflow's default" do
    # Bare call: the column does not exist before the migration, so there is no state to compare against.
    migrate

    expect(Workflow.where(id: [configured, empty]).pluck(:default_status_id)).to all(eq(global_default.id))
  end

  it "lets the roles a workflow configures stay in its default status" do
    expect { migrate }
      .to change { configured.status_transitions.exists?(role:, old_status: global_default, new_status: global_default) }
      .from(false).to(true)
  end

  it "adds no transition to a workflow without any" do
    expect { migrate }.not_to change { empty.status_transitions.count }.from(0)
  end
end
