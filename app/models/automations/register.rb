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

module Automations::Register
  class << self
    def actions
      [
        Automations::Actions::AssignedTo,
        Automations::Actions::Responsible,
        Automations::Actions::Status,
        Automations::Actions::Priority,
        Automations::Actions::CustomField,
        Automations::Actions::Type,
        Automations::Actions::Project,
        Automations::Actions::Notify,
        Automations::Actions::DoneRatio,
        Automations::Actions::EstimatedHours,
        Automations::Actions::StartDate,
        Automations::Actions::DueDate,
        Automations::Actions::Date
      ]
    end

    def triggers
      [
        Automations::Triggers::Button,
        Automations::Triggers::StatusChanged
      ]
    end

    # Triggers an admin can add through the automations form. Event triggers are
    # gated behind the automations feature flag (their form support follows later);
    # the engine itself always sees every registered trigger via .triggers.
    def user_configurable_triggers
      return [Automations::Triggers::Button] unless OpenProject::FeatureDecisions.automations_active?

      triggers
    end

    # The registered trigger classes that react to a change touching any of the
    # given attribute keys. Lets the engine short-circuit before hitting the database.
    def triggers_watching(change_keys)
      keys = Array(change_keys).map(&:to_sym)
      triggers.select { |trigger| trigger.watches.intersect?(keys) }
    end

    def any_trigger_watches?(change_keys)
      triggers_watching(change_keys).any?
    end

    def conditions
      [
        Automations::Conditions::Status,
        Automations::Conditions::Role,
        Automations::Conditions::Type,
        Automations::Conditions::Project
      ]
    end
  end
end
