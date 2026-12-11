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
require Rails.root.join("db/migrate/20261211110000_remove_is_default_from_statuses.rb")

RSpec.describe AddDefaultStatusToWorkflows, type: :model do
  subject(:migrate) do
    ActiveRecord::Migration.suppress_messages { described_class.new.up }
    Workflow.reset_column_information
  end

  shared_let(:global_default) { create(:default_status) }
  shared_let(:workflows) { create_list(:named_workflow, 2) }

  before do
    ActiveRecord::Migration.suppress_messages do
      # It reads the global default flag, which a later migration drops.
      RemoveIsDefaultFromStatuses.new.down
      described_class.new.down
    end
    ActiveRecord::Base.connection.execute("UPDATE statuses SET is_default = (id = #{global_default.id})")
    Workflow.reset_column_information
  end

  after do
    Workflow.reset_column_information
    Status.reset_column_information
  end

  it "makes the global default status every workflow's default" do
    # Bare call: the column does not exist before the migration, so there is no state to compare against.
    migrate

    expect(Workflow.where(id: workflows).pluck(:default_status_id)).to all(eq(global_default.id))
  end
end
