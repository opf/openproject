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
  module V3
    module Utilities
      class CustomFieldInjector
        module LinkValueGetter
          def self.link_for(custom_field)
            ->(*) do
              next unless represented.available_custom_fields.include?(custom_field)

              # we can't use the generated accessor (e.g. represented.send :custom_field_1) here,
              # because we need to generate a link even if the id does not belong to an existing
              # object (that behavior is only required for form payloads)
              values = Methods.link_value_getter_values represented, custom_field, current_user

              if custom_field.multi_value?
                values
              else
                values.first || Methods.single_empty_value
              end
            end
          end

          ##
          # Since the block returned by .new above is `instance_exec`'d some place else we need to
          # refer to this module in order to be able to split up the logic into methods.
          module Methods
            extend API::V3::Utilities::PathHelper

            module_function

            def link_value_getter_values(represented, custom_field, current_user)
              Array(represented.custom_value_for(custom_field)).flat_map do |custom_value|
                if custom_value && unknown_principal_set?(custom_field, custom_value, current_user)
                  [single_empty_value]
                elsif custom_value && custom_value.value.present?
                  [link_value(custom_value, custom_field)]
                else
                  []
                end
              end
            end

            def unknown_principal_set?(custom_field, custom_value, current_user)
              custom_field.field_format == "user" &&
                custom_value.value.present? &&
                custom_value.value_changed? &&
                !custom_value.typed_value&.visible?(current_user)
            end

            def link_value(custom_value, custom_field)
              if custom_value.available_in_project?
                { title: link_value_title(custom_value, custom_field), href: link_value_href(custom_field, custom_value) }
              else
                { title: I18n.t(:label_custom_value_no_longer_available), href: API::V3::URN_UNDISCLOSED }
              end
            end

            def link_value_href(custom_field, custom_value)
              # only use ids for url
              return unless custom_value.value.to_i.to_s == custom_value.value

              path_method = link_value_path_method(custom_field, custom_value)
              api_v3_paths.send(path_method, custom_value.value)
            end

            def link_value_path_method(custom_field, custom_value)
              case custom_field.field_format
              when "user"
                derive_principal_path_method(custom_value)
              when "list"
                :custom_option
              when "hierarchy", "weighted_item_list"
                :custom_field_item
              else
                custom_field.field_format
              end
            end

            def derive_principal_path_method(custom_value)
              API::V3::Principals::PrincipalType.for(custom_value.typed_value)
            end

            def link_value_title(custom_value, custom_field)
              if custom_value.typed_value.respond_to?(:name)
                custom_value.typed_value.name
              elsif custom_field.hierarchical_list?
                custom_value.formatted_value
              else
                custom_value.typed_value
              end
            end

            ##
            # While multi value custom fields are expected to simply return an empty array
            # if they have no value a normal single value custom field is expected by
            # the frontend to return a single element with a null href and title.
            def single_empty_value
              { href: nil, title: nil }
            end
          end
        end
      end
    end
  end
end
