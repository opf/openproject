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

module Automations
  module Triggers
    class Base < ApplicationRecord
      self.table_name = "automation_triggers"

      belongs_to :automation, inverse_of: :triggers

      validates :type, inclusion: { in: ->(_) { Automations::Register.triggers.map(&:name) } }

      def self.key
        name.demodulize.underscore.to_sym
      end

      def self.human_name
        I18n.t("automations.triggers.#{key}.label", default: name.demodulize)
      end

      # Attribute keys (symbols) whose change wakes this trigger; empty means it
      # does not react to work package changes (e.g. a manual button).
      def self.watches
        []
      end

      # Whether the automations form can render and configure this trigger.
      def self.configurable_in_form?
        false
      end

      delegate :key, :human_name, :watches, to: :class

      def matched_by?(_context)
        false
      end

      # The work packages this trigger presents for conditions to filter. Event
      # triggers yield the single changed work package; schedule triggers a query set.
      def candidate_work_packages(context)
        matched_by?(context) ? Array(context.work_package) : []
      end
    end
  end
end
