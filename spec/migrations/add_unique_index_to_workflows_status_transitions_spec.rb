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
require Rails.root.join("db/migrate/20261204100000_add_unique_index_to_workflows_status_transitions.rb")

RSpec.describe AddUniqueIndexToWorkflowsStatusTransitions, type: :model do
  subject(:migrate) { ActiveRecord::Migration.suppress_messages { described_class.new.up } }

  shared_let(:workflow) { create(:named_workflow) }
  shared_let(:role) { create(:project_role) }
  shared_let(:status_a) { create(:status) }
  shared_let(:status_b) { create(:status) }

  let(:transition) do
    { workflow_id: workflow.id, role_id: role.id, old_status_id: status_a.id, new_status_id: status_b.id,
      author: false, assignee: false }
  end

  before do
    ActiveRecord::Migration.suppress_messages { described_class.new.down }
    rows.each { Workflows::StatusTransition.insert_all([it]) }
  end

  # insert_all caches the indexes it saw without this one; the rollback does not reset that cache.
  after { Workflows::StatusTransition.reset_column_information }

  def stored(attributes) = Workflows::StatusTransition.where(attributes)

  context "with duplicated transitions" do
    let(:rows) { [transition, transition, transition] }

    it "keeps a single one" do
      expect { migrate }.to change { stored(transition).count }.from(3).to(1)
    end
  end

  context "with transitions that differ only by applying to the author or the assignee" do
    let(:rows) { [transition, transition.merge(author: true), transition.merge(assignee: true)] }

    it "keeps them all" do
      expect { migrate }.not_to change { stored(transition.except(:author, :assignee)).count }.from(3)
    end
  end

  context "with a single transition" do
    let(:rows) { [transition] }

    it "refuses a duplicate afterwards" do
      # Bare call: what is asserted is an insert made after the migration, not a state it changes.
      migrate

      expect { Workflows::StatusTransition.create!(transition) }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end
end
