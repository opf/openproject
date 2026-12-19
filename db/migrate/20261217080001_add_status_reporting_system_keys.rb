# frozen_string_literal: true

#-- copyright
# OpenProject is an open source project management software.
# Copyright (C) the OpenProject GmbH
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License version 3.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

class AddStatusReportingSystemKeys < ActiveRecord::Migration[8.1]
  def up
    add_column :types, :system_key, :string
    add_index :types, :system_key, unique: true
    add_column :statuses, :system_key, :string
    add_index :statuses, :system_key, unique: true

    Type.reset_column_information
    Status.reset_column_information
    StatusReporting::InstallBuiltInTypeService.new.call
  end

  def down
    remove_column :statuses, :system_key
    remove_column :types, :system_key
  end
end
