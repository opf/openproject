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

class CreateStatusReportingDeliveries < ActiveRecord::Migration[8.1]
  def change
    create_table :status_reporting_deliveries do |t|
      t.references :connection, null: false, index: false,
                                foreign_key: { to_table: :status_reporting_connections, on_delete: :cascade }
      t.references :work_package, null: false, foreign_key: { on_delete: :cascade }
      t.date :period_start, null: false
      t.date :period_end, null: false
      t.integer :revision, null: false
      t.timestamps

      t.index %i[connection_id work_package_id period_start period_end revision],
              unique: true,
              name: "index_status_reporting_deliveries_on_report_revision"
    end
  end
end
