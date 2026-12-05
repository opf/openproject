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

class RenameGitlabUserIdToWebhookUserId < ActiveRecord::Migration[8.1]
  def up
    rename_option(type: "Repositories::GitlabProvider", from: "gitlab_user_id", to: "webhook_user_id")
  end

  def down
    rename_option(type: "Repositories::GitlabProvider", from: "webhook_user_id", to: "gitlab_user_id")
  end

  private

  # Rows without the key must stay without it, because a key holding null means
  # that an admin explicitly allowed any webhook user.
  def rename_option(type:, from:, to:)
    execute(<<~SQL.squish)
      UPDATE repository_providers
      SET options = (options - #{quote(from)}) || jsonb_build_object(#{quote(to)}, options -> #{quote(from)})
      WHERE type = #{quote(type)} AND options ? #{quote(from)}
    SQL
  end
end
