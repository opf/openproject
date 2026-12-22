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

module WorkPackages
  module CommentAudiences
    class << self
      def register(audience)
        key = audience.key.to_s
        raise ArgumentError, "The comment audience #{key} is already registered" if registry.key?(key)

        registry[key] = audience
      end

      def find(key)
        registry[key.to_s]
      end

      def resolve(key) = key.blank? ? default : find(key)

      def default
        registry.fetch("regular")
      end

      def available_for(work_package:, user:)
        registry.values.select { it.available?(work_package:, user:) }
      end

      def of(journal)
        unless journal.journable_type == WorkPackage.name
          raise ArgumentError, "Only work package comments have an audience, not #{journal.journable_type} journals"
        end

        find(journal.audience) || default
      end

      def delivery(journal) = of(journal).delivery(journal)

      def recorded_delivery(cause) = find(cause.audience)&.recorded_delivery(cause)

      def redeliverable(journal, user:)
        audience = of(journal)
        audience if audience.redeliverable?(journal, user:)
      end

      def delivery_changed_journal_ids(work_package:, since:)
        registry.values.flat_map { it.delivery_changed_journal_ids(work_package:, since:) }.uniq
      end

      private

      def registry
        @registry ||= [Regular.new, Internal.new].index_by(&:key)
      end
    end
  end
end
