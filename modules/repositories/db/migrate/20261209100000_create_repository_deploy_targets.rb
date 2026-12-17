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

class CreateRepositoryDeployTargets < ActiveRecord::Migration[8.1]
  def change
    create_table :repository_deploy_targets do |t|
      t.references :provider, null: false, index: false, foreign_key: { to_table: :repository_providers, on_delete: :cascade }

      t.string :type, null: false
      t.string :repository, null: false
      t.string :name, null: false
      t.string :url, null: false
      t.jsonb :options, null: false, default: {}

      t.timestamps precision: nil, null: false

      t.index %i[provider_id repository url], unique: true
    end

    create_table :repository_deploy_status_checks do |t|
      t.references :deploy_target, null: false, index: false,
                                   foreign_key: { to_table: :repository_deploy_targets, on_delete: :cascade }
      t.references :merge_request, null: false, foreign_key: { to_table: :repository_merge_requests, on_delete: :cascade }

      t.string :core_sha
      t.datetime :deployed_at, precision: nil

      t.timestamps precision: nil, null: false

      t.index %i[deploy_target_id merge_request_id], unique: true
    end
  end
end
