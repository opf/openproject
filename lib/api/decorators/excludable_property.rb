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

module API
  module Decorators
    module ExcludableProperty
      extend ::ActiveSupport::Concern

      class_methods do
        # Provides an expanded list or properties.
        # Returned property names are only return, if the are defined,
        # and will be deduplicated (e.g. ["@formattable", "description"]).
        def expand_exclusions(exclusions)
          return if exclusions.blank?

          exclusions.flat_map do |name|
            case name.to_s
            when "@formattable"
              representable_attrs.each_with_object([]) do |definition, result|
                result << definition.name.to_sym if definition[:formattable]
              end
            else
              name.to_sym if representable_attrs[name.to_s]
            end
          end.compact.uniq
        end
      end

      included do
        def to_json_option_extras
          extras = if expanded_exclusions.present?
                     { exclude: expanded_exclusions }
                   else
                     {}
                   end

          super.merge(extras)
        end

        def expanded_exclusions
          self.class.expand_exclusions(@excludes&.keys)&.map(&:to_sym) || []
        end
      end

      def meta_properties # rubocop:disable Metrics/AbcSize
        excluded = expanded_exclusions
                     .filter_map { |name| representable_attrs[name.to_s] }
                     .map do |definition|
                       if definition[:as]
                         instance_exec(&definition[:as])
                       else
                         self.class.as_strategy.call(name.to_s)
                       end
                     end

        return super if excluded.empty?

        super.merge(excluded:)
      end
    end
  end
end
