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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.

class StopJournalingWorkPackageCategoryId < ActiveRecord::Migration[8.1]
  def up; end

  # Reverting the code makes journaling compare work_package_journals.category_id again, so rows written
  # without a value are refilled from their category snapshot to avoid a spurious journal on the next save.
  def down
    say_with_time "Refilling work_package_journals.category_id from work_package_category_journals" do
      execute <<~SQL.squish
        UPDATE work_package_journals
        SET category_id = first_categories.category_id
        FROM (
          SELECT DISTINCT ON (journals.data_id) journals.data_id, snapshots.category_id
          FROM work_package_category_journals snapshots
          INNER JOIN journals ON journals.id = snapshots.journal_id
          LEFT JOIN categories ON categories.id = snapshots.category_id
          WHERE journals.data_type = 'Journal::WorkPackageJournal'
          ORDER BY journals.data_id, categories.id IS NULL, LOWER(categories.name), snapshots.category_id
        ) first_categories
        WHERE work_package_journals.id = first_categories.data_id
          AND work_package_journals.category_id IS NULL
      SQL
    end
  end
end
