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

class CreateStatusReportingImportReferences < ActiveRecord::Migration[8.1]
  def change
    create_sources
    create_project_references
    create_work_package_references
    create_revisions
  end

  private

  def create_sources
    create_table :status_reporting_sources do |t|
      t.references :oauth_application, foreign_key: { on_delete: :nullify }, index: { unique: true }
      t.string :namespace, null: false, index: { unique: true }
      t.timestamps
    end
  end

  def create_project_references
    create_table :status_reporting_project_references do |t|
      t.references :source, null: false, foreign_key: { to_table: :status_reporting_sources, on_delete: :cascade }
      t.references :project, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.string :remote_id, null: false
      t.datetime :source_updated_at
      t.index %i[source_id remote_id], unique: true
      t.timestamps
    end
  end

  def create_work_package_references
    create_table :status_reporting_work_package_references do |t|
      t.references :source, null: false, foreign_key: { to_table: :status_reporting_sources, on_delete: :cascade }
      t.references :work_package, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.references :project_reference,
                   index: false, foreign_key: { to_table: :status_reporting_project_references, on_delete: :cascade }
      t.string :remote_id, null: false
      t.date :period_start
      t.date :period_end
      t.integer :revision
      t.datetime :source_updated_at
      t.index %i[source_id remote_id], unique: true, name: :idx_status_report_work_package_source
      t.index %i[project_reference_id period_start period_end], unique: true, name: :idx_status_report_work_package_period
      t.timestamps
    end
  end

  def create_revisions
    create_table :status_reporting_revisions do |t|
      t.references :work_package_reference,
                   null: false, foreign_key: { to_table: :status_reporting_work_package_references, on_delete: :cascade },
                   index: false
      t.integer :number, null: false
      t.string :payload_digest, null: false
      t.index %i[work_package_reference_id number], unique: true, name: :idx_status_report_revision_number
      t.timestamps
    end
  end
end
