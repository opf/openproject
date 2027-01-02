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

class PreserveStatusReportingDeliverySnapshots < ActiveRecord::Migration[8.1]
  def change
    remove_foreign_key :status_reporting_deliveries, :status_reporting_connections,
                       column: :connection_id, on_delete: :cascade
    change_column_null :status_reporting_deliveries, :connection_id, true
    add_foreign_key :status_reporting_deliveries, :status_reporting_connections,
                    column: :connection_id, on_delete: :nullify
    add_snapshot_columns
  end

  private

  def add_snapshot_columns
    change_table :status_reporting_deliveries, bulk: true do |t|
      t.uuid :delivery_id
      t.text :snapshot
      t.string :content_digest
      t.string :destination_name
      t.string :destination_url
      t.references :actor, index: false, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :acknowledged_at
      t.datetime :activity_recorded_at
      t.datetime :rejected_at
    end

    add_index :status_reporting_deliveries, :delivery_id, unique: true
  end
end
