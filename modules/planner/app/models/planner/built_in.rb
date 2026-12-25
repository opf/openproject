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
#++

module Planner
  # The type, form, workflow, day part field and role behind to-dos are defined by OpenProject. They are
  # left out of the administration, and nobody can change them.
  module BuiltIn
    class << self
      def type_id = stored("type_id")
      def workflow_id = stored("workflow_id")
      def form_configuration_id = stored("form_configuration_id")
      def day_part_field_id = stored("day_part_field_id")
      def role_id = stored("role_id")
      def form_revision = stored("form_revision")

      def remember(**values)
        Setting.plugin_openproject_planner = Setting.plugin_openproject_planner.merge(values.stringify_keys)
      end

      def unlock
        previous = unlocked?
        self.unlocked = true
        yield
      ensure
        self.unlocked = previous
      end

      def unlocked? = ActiveSupport::IsolatedExecutionState[:planner_built_in_unlocked].present?

      private

      def stored(key) = Setting.plugin_openproject_planner[key]

      def unlocked=(value)
        ActiveSupport::IsolatedExecutionState[:planner_built_in_unlocked] = value
      end
    end
  end
end
