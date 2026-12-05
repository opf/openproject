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

class AddITSMPortalFieldConfiguration < ActiveRecord::Migration[8.1]
  def up
    add_column :type_variants, :itsm_portal_configuration, :jsonb

    execute <<~SQL.squish
      UPDATE type_variants
      SET itsm_portal_configuration = '{"enabled":true}'::jsonb
      WHERE id IN (
        SELECT project_types.variant_id
        FROM itsm_request_forms
        JOIN project_types ON project_types.type_id = itsm_request_forms.type_id
          AND project_types.project_id = itsm_request_forms.project_id
      )
    SQL

    create_table :itsm_portal_requests do |t|
      t.references :work_package, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.references :type_variant, foreign_key: { on_delete: :nullify }
      t.jsonb :submitted_fields, null: false, default: {}
      t.timestamps
    end
  end

  def down
    drop_table :itsm_portal_requests
    remove_column :type_variants, :itsm_portal_configuration
  end
end
