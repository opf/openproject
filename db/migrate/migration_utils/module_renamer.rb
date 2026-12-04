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

module Migration
  module MigrationUtils
    class ModuleRenamer
      class << self
        def add_to_enabled(new_module, old_modules)
          execute <<~SQL.squish
            INSERT INTO
              enabled_modules (
                project_id,
                name
              )
            SELECT
              DISTINCT(project_id),
              '#{new_module}'
            FROM
              enabled_modules
            WHERE
              name IN (#{comma_separated_strings(old_modules)})
              AND NOT EXISTS (
                SELECT 1
                FROM enabled_modules existing
                WHERE existing.project_id = enabled_modules.project_id
                  AND existing.name = '#{new_module}'
              )
          SQL
        end

        def remove_from_enabled(modules)
          execute <<~SQL.squish
            DELETE FROM
              enabled_modules
            WHERE
              name IN (#{comma_separated_strings(modules)})
          SQL
        end

        def add_to_default(new_modules, old_modules)
          # avoid creating the settings implicitly on new installations
          setting = Setting.find_by(name: "default_projects_modules")
          return if setting.nil?

          if setting.value.intersect?(Array(old_modules))
            Setting.default_projects_modules = setting.value | Array(new_modules)
          end
        end

        def remove_from_default(names)
          # avoid creating the settings implicitly on new installations
          setting = Setting.find_by(name: "default_projects_modules")
          return if setting.nil?

          Setting.default_projects_modules = setting.value - Array(names)
        end

        private

        def execute(string)
          ActiveRecord::Base.connection.execute string
        end

        def comma_separated_strings(array)
          Array(array).map { |i| "'#{i}'" }.join(", ")
        end
      end
    end
  end
end
