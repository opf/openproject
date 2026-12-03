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

class AddNonNullConstraintsToJiraNameAndUrl < ActiveRecord::Migration[8.1]
  def change
    up_only do
      execute <<~SQL.squish
        UPDATE jiras SET url = 'https://jira.invalid'
        WHERE url IS NULL OR btrim(url) = ''
      SQL
      execute <<~SQL.squish
        UPDATE jiras SET name = url
        WHERE name IS NULL OR btrim(name) = ''
      SQL
    end

    change_table(:jiras, bulk: true) do |t|
      t.change_null :name, false
      t.change_null :url, false
    end
  end
end
