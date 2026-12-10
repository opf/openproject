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

require Rails.root.join("db/migrate/migration_utils/module_renamer")

# CopyGithubPermission and AddRepositoriesModuleFromGithub already granted the repositories equivalents.
class RemoveGithubModule < ActiveRecord::Migration[8.1]
  def up
    RolePermission.delete_by(permission: "show_github_content")
    ::Migration::MigrationUtils::ModuleRenamer.remove_from_enabled("github")
    ::Migration::MigrationUtils::ModuleRenamer.remove_from_default("github")
  end

  def down
    # not reversing migration, since we can't know whether the repositories permission and module were granted
    # through GitHub or for another reason (e.g. via GitLab). Restoring them only matters for the removed
    # github_integration code anyway, so blocking rollbacks would be too restrictive.
  end
end
