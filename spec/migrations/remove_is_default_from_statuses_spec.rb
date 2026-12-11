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
require Rails.root.join("db/migrate/20261211110000_remove_is_default_from_statuses.rb")

RSpec.describe RemoveIsDefaultFromStatuses, type: :model do
  shared_let(:new_status) { create(:status, name: "New") }
  shared_let(:backlog) { create(:status, name: "Backlog") }

  before_all do
    create(:named_workflow, default_status: new_status)
    create_list(:named_workflow, 2, default_status: backlog)
  end

  after { Status.reset_column_information }

  def migrate(direction) = ActiveRecord::Migration.suppress_messages { described_class.new.public_send(direction) }

  def statuses_marked_default = ActiveRecord::Base.connection.select_values("SELECT name FROM statuses WHERE is_default")

  it "drops the column" do
    migrate(:down)
    migrate(:up)

    expect(ActiveRecord::Base.connection.column_exists?(:statuses, :is_default)).to be false
  end

  it "rolls back to the status most workflows start in" do
    migrate(:down)

    expect(statuses_marked_default).to contain_exactly("Backlog")
  end
end
