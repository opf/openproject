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

require "roar/decorator"
require "roar/hypermedia"
require "roar/json/hal"

module API
  module Decorators
    class Single < ::Roar::Decorator
      include ::Roar::JSON::HAL
      include ::Roar::Hypermedia
      include ::API::Decorators::SelfLink
      include ::API::V3::Utilities::PathHelper

      attr_reader :current_user, :embed_links

      class_attribute :as_strategy
      self.as_strategy = ::API::Utilities::CamelCasingStrategy.new

      # Use this to create our own representers, giving them a chance to override the instantiation
      # if desired.
      # Explicitly forwards all arguments to new, to avoid having to override #create on subclasses
      # such as collection
      def self.create(...)
        new(...)
      end

      def initialize(model, current_user:, embed_links: false)
        raise "no represented object passed" if model_required? && model.nil?

        @current_user = current_user
        @embed_links = embed_links

        super(model)
      end

      property :_type,
               exec_context: :decorator,
               render_nil: false,
               writable: false

      # List of associations that shall be eager_load'ed when rendering entities represented by this decorator.
      # This is a hint for renderers of this representer.
      class_attribute :to_eager_load

      # List of associations that shall be preload'ed when rendering entities represented by this decorator.
      # This is a hint for renderers of this representer.
      class_attribute :to_preload

      class_attribute :checked_permissions

      # Override in subclasses to specify the JSON indicated "_type" of this representer
      def _type; end

      def call_or_send_to_represented(callable_or_name)
        if callable_or_name.respond_to? :call
          instance_exec(&callable_or_name)
        else
          represented.send(callable_or_name)
        end
      end

      def call_or_use(callable_or_value)
        if callable_or_value.respond_to? :call
          instance_exec(&callable_or_value)
        else
          callable_or_value
        end
      end

      def embed_link?(name)
        case embed_links
        when true
          true
        when false, nil
          false
        else
          embed_links.include?(name)
        end
      end

      # If a subclass does not depend on a model being passed to this class, it can override
      # this method and return false. Otherwise it will be enforced that the model of each
      # representer is non-nil.
      def model_required?
        true
      end

      def to_json(options = {})
        class_name = self.class.name.presence || self.class.superclass.name

        TRACER.in_span("#{class_name} to_json") do
          super(options.merge(to_json_option_extras))
        end
      end

      # Meant to be overloaded by a subclass. MUST be a hash. Will be passed
      # to #to_json.
      def to_json_option_extras
        {}
      end

      # Only used by CachedRepresenter to construct a cache key. Currently
      # only overloaded by ExcludableProperty. This is here to make the load
      # order of concerns irrelevant.
      def expanded_exclusions
        []
      end

      # Contents of the _meta property for representers rendering one. Concerns
      # contributing to it merge their part into the result of super.
      def meta_properties
        {}
      end
    end
  end
end
