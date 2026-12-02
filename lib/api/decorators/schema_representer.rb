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
    class SchemaRepresenter < Single
      module InstanceMethods
        module_function

        def call_or_use(object)
          if object.respond_to? :call
            instance_exec(&object)
          else
            object
          end
        end

        def call_or_translate(object, rep_class = self.class.represented_class)
          if object.respond_to? :call
            instance_exec(&object)
          else
            rep_class.human_attribute_name(object)
          end
        end
      end

      class << self
        def schema(property,
                   type:,
                   name_source: property,
                   as: camelize(property),
                   location: nil,
                   required: true,
                   has_default: false,
                   writable: default_writable_property(property),
                   attribute_group: nil,
                   min_length: nil,
                   max_length: nil,
                   minimum: nil,
                   maximum: nil,
                   regular_expression: nil,
                   options: {},
                   formula: nil,
                   show_if: true,
                   description: nil,
                   deprecated: nil,
                   placeholder: nil)
          getter = ->(*) do
            schema_property_getter(type:,
                                   name_source:,
                                   required:,
                                   has_default:,
                                   writable:,
                                   attribute_group:,
                                   min_length:,
                                   max_length:,
                                   minimum:,
                                   maximum:,
                                   regular_expression:,
                                   options:,
                                   formula:,
                                   location:,
                                   description:,
                                   deprecated:,
                                   placeholder:)
          end

          schema_property(property,
                          getter:,
                          show_if:,
                          required:,
                          has_default:,
                          name_source:,
                          as:,
                          type:)
        end

        def schema_with_allowed_link(property,
                                     href_callback:,
                                     type: make_type(property),
                                     name_source: property,
                                     as: camelize(property),
                                     required: true,
                                     has_default: false,
                                     writable: default_writable_property(property),
                                     attribute_group: nil,
                                     show_if: true)
          getter = ->(*) do
            schema_with_allowed_link_property_getter(type,
                                                     name_source,
                                                     required,
                                                     has_default,
                                                     writable,
                                                     attribute_group,
                                                     href_callback)
          end

          schema_property(property,
                          getter:,
                          show_if:,
                          required:,
                          has_default:,
                          name_source:,
                          as:)
        end

        def schema_with_allowed_collection(property,
                                           value_representer:,
                                           link_factory:,
                                           type: make_type(property),
                                           name_source: property,
                                           as: camelize(property),
                                           values_callback: -> do
                                             represented.assignable_values(property, current_user)
                                           end,
                                           required: true,
                                           has_default: false,
                                           writable: default_writable_property(property),
                                           attribute_group: nil,
                                           deprecated: nil,
                                           description: nil,
                                           options: nil,
                                           show_if: true)
          getter = ->(*) do
            schema_with_allowed_collection_getter(type,
                                                  name_source,
                                                  current_user,
                                                  value_representer,
                                                  link_factory,
                                                  required,
                                                  has_default,
                                                  writable,
                                                  attribute_group,
                                                  values_callback,
                                                  nil,
                                                  deprecated,
                                                  description,
                                                  options)
          end

          schema_property(property,
                          getter:,
                          show_if:,
                          required:,
                          has_default:,
                          name_source:,
                          as:)
        end

        def schema_with_allowed_string_collection(property,
                                                  type: make_type(property),
                                                  name_source: property,
                                                  as: camelize(property),
                                                  values_callback: -> do
                                                    represented.assignable_values(property, current_user)
                                                  end,
                                                  required: true,
                                                  has_default: false,
                                                  writable: default_writable_property(property),
                                                  attribute_group: nil,
                                                  show_if: true)
          getter = ->(*) do
            schema_with_allowed_collection_getter(type,
                                                  name_source,
                                                  current_user,
                                                  nil,
                                                  nil,
                                                  required,
                                                  has_default,
                                                  writable,
                                                  attribute_group,
                                                  values_callback,
                                                  ->(*) {
                                                    next unless allowed_values

                                                    allowed_values
                                                  })
          end

          schema_property(property,
                          getter:,
                          show_if:,
                          required:,
                          has_default:,
                          name_source:,
                          as:)
        end

        # rubocop:disable-next Naming/MethodParameterName
        def schema_property(property,
                            getter:,
                            show_if:,
                            required:,
                            has_default:,
                            name_source:,
                            as:,
                            type: nil)
          raise ArgumentError unless property

          property property,
                   as:,
                   exec_context: :decorator,
                   getter:,
                   if: show_if,
                   required:,
                   has_default:,
                   formattable: type == "Formattable",
                   name_source: lambda {
                     API::Decorators::SchemaRepresenter::InstanceMethods
                       .call_or_translate name_source, represented_class
                   }
        end

        def represented_class; end

        private

        def make_type(property_name)
          property_name.to_s.camelize
        end

        def default_writable_property(property)
          -> do
            if represented.respond_to?(:writable?)
              property_name = ::API::Utilities::PropertyNameConverter.to_ar_name(
                property,
                context: represented.model,
                collapse_cf_name: false
              )

              represented.writable?(property_name)
            else
              false
            end
          end
        end
      end

      include InstanceMethods

      # rubocop:disable-next Lint/UnusedMethodArgument
      # NOTE: excludes is currently only used by WorkPackageSchemaRepresenter, but since .create is
      # called dynamically it must at least accept excludes:
      def self.create(represented, current_user:, self_link: nil, form_embedded: false, excludes: {})
        new(represented,
            self_link:,
            current_user:,
            form_embedded:)
      end

      def self.representable_definitions
        representable_config = representable_attrs

        # For reasons beyond me, Representable::Config contains the definitions
        #  * nested in [:definitions] in some envs, e.g. development
        #  * directly in other envs, e.g. test
        representable_config.try(:definitions) || representable_config
      end

      def initialize(represented,
                     current_user:,
                     self_link: nil,
                     form_embedded: false)
        self.form_embedded = form_embedded
        self.self_link = self_link

        super(represented, current_user:)
      end

      link :self do
        { href: self_link } if self_link
      end

      property :_dependencies,
               exec_context: :decorator

      attr_accessor :form_embedded,
                    :self_link

      def _type
        "Schema"
      end

      def _dependencies
        []
      end

      def schema_property_getter(type:,
                                 name_source:,
                                 required:,
                                 has_default:,
                                 writable:,
                                 attribute_group:,
                                 min_length:,
                                 max_length:,
                                 minimum:,
                                 maximum:,
                                 regular_expression:,
                                 options:,
                                 formula:,
                                 location:,
                                 description:,
                                 deprecated:,
                                 placeholder:)
        schema = ::API::Decorators::PropertySchemaRepresenter
                 .new(type: call_or_use(type),
                      name: call_or_translate(name_source),
                      location:,
                      description: call_or_use(description),
                      required: call_or_use(required),
                      has_default: call_or_use(has_default),
                      writable: call_or_use(writable),
                      attribute_group: call_or_use(attribute_group),
                      deprecated:,
                      placeholder: call_or_use(placeholder))

        { min_length:, max_length:, minimum:, maximum:, regular_expression:, options:, formula: }
          .each { |attribute, value| schema.public_send(:"#{attribute}=", value) }

        schema
      end

      def schema_with_allowed_link_property_getter(type,
                                                   name_source,
                                                   required,
                                                   has_default,
                                                   writable,
                                                   attribute_group,
                                                   href_callback)
        representer = ::API::Decorators::AllowedValuesByLinkRepresenter
                      .new(type: call_or_use(type),
                           name: call_or_translate(name_source),
                           location: :link,
                           required: call_or_use(required),
                           has_default: call_or_use(has_default),
                           writable: call_or_use(writable),
                           attribute_group: call_or_use(attribute_group))

        if form_embedded
          representer.allowed_values_href = instance_eval(&href_callback)
        end

        representer
      end

      def schema_with_allowed_collection_getter(type,
                                                name_source,
                                                current_user,
                                                value_representer,
                                                link_factory,
                                                required,
                                                has_default,
                                                writable,
                                                attribute_group,
                                                values_callback,
                                                allowed_values_getter,
                                                deprecated = nil,
                                                description = nil,
                                                options = nil)
        attributes = { type: call_or_use(type),
                       name: call_or_translate(name_source),
                       current_user:,
                       value_representer:,
                       link_factory: wrap_link_factory(link_factory),
                       required: call_or_use(required),
                       has_default: call_or_use(has_default),
                       writable: call_or_use(writable),
                       attribute_group: call_or_use(attribute_group),
                       deprecated: call_or_use(deprecated),
                       description: call_or_use(description),
                       options: call_or_use(options) }

        attributes[:allowed_values_getter] = allowed_values_getter if allowed_values_getter

        representer = ::API::Decorators::AllowedValuesByCollectionRepresenter
                      .new(**attributes)

        if form_embedded
          representer.allowed_values = instance_exec(&values_callback)
        end

        representer
      end

      def wrap_link_factory(link_factory)
        return link_factory unless link_factory

        ->(value) { instance_exec(value, &link_factory) }
      end

      def self.camelize(symbol)
        symbol.to_s.camelize(:lower).to_sym
      end
    end
  end
end
