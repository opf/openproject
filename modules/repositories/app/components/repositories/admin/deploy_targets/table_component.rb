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
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Repositories::Admin::DeployTargets
  class TableComponent < OpPrimer::BorderBoxTableComponent
    columns :name, :repository, :last_deployed_at
    main_column :name
    mobile_columns :name, :repository

    def row_class = RowComponent
    def has_actions? = true
    def sortable? = false
    def paginated? = false

    def headers
      [
        [:name, { caption: Repositories::DeployTarget.human_attribute_name(:name) }],
        [:repository, { caption: Repositories::DeployTarget.human_attribute_name(:repository) }],
        [:last_deployed_at, { caption: t(".last_deployed_at") }]
      ]
    end

    def container_id = "repository-deploy-targets-table"
    def mobile_title = I18n.t("repositories.admin.deploy_targets.tab")
    def blank_icon = :rocket
    def blank_title = t(".blank_title")
    def blank_description = t(".blank_description")
  end
end
