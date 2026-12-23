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

module McpTools
  class SearchTool < Base
    MAX_FILTER_VALUES = 100

    class << self
      def pagination_enabled?
        @pagination_enabled || false
      end

      def enable_pagination
        @pagination_enabled = true
      end

      PAGE = {
        type: "integer",
        minimum: 1,
        default: 1,
        description: "Page number for pagination. If no page is defined, the first result set is returned. " \
                     "To get the rest of the results, use a page number of 2 or higher."
      }.freeze

      LEVEL_OF_DETAIL = {
        type: "string",
        enum: %w[reduced full],
        description: "How much information to return per result item. 'reduced' is the default where a tool offers " \
                     "one, 'full' returns every attribute and link available."
      }.freeze

      def input_schema(schema = nil)
        return super unless schema

        shared = { properties: { level_of_detail: LEVEL_OF_DETAIL } }
        shared[:properties][:page] = PAGE if pagination_enabled?

        # The arguments of the shared search shape are always offered. A tool may document one of
        # them in more detail than this, but not leave it out.
        super(schema.deep_merge(shared) { |_key, documented, _| documented })
      end

      ##
      # Defines a filter for selecting results through input parameters. Only one of filter_proc and filter_class are allowed at
      # the same time. If none is provided, a default where-based filter is created, using name as the filtered attribute name.
      #
      # Depending on its input schema a parameter takes a single value or a list to match any element of. Sometimes a
      # the filter behind the search may not properly support it, e.g. NameFilter with the "~" operator would silently
      # ignore all but the first, so we need to check before advertising a list, because surprising results for the LLM
      # would be worse.
      #
      # Filters defined here can later be applied by the tool implementation using #apply_filters.
      #
      # @param name [Symbol] The name of the input parameter used for filtering.
      # @param filter_class [String] Class name of a shared filter implementation to be used to perform filtering,
      #                              inheriting from Queries::Filters::Base.
      # @param operator [String] When using a filter_class, this is the operator that will be used for filtering. Default: "="
      # @param filter_proc [Proc] A callback procedure used for filtering that must accept two arguments:
      #                           The base scope that the filter applies to and the value that's used as a filter input.
      #
      # @example
      #   filter :id
      #
      # @example
      #   filter :name, filter_class: Queries::Projects::Filters::NameFilter, operator: "~"
      #
      # @example
      #   filter :status, filter_proc: ->(scope, value) { scope.where(status_name: value) }
      def filter(name, filter_class: nil, filter_proc: nil, operator: "=")
        if filter_class && filter_proc
          raise ArgumentError, "filter_proc and filter_class are mutually exclusive, please only specify one"
        end

        if filter_class
          filter_proc = ->(scope, value) { filter_class.constantize.create!(operator:, values: Array(value)).apply_to(scope) }
        elsif !filter_proc
          filter_proc = ->(scope, value) { scope.where(name.to_sym => value) }
        end

        filters[name.to_sym] = filter_proc
      end

      def filters
        @filters ||= {}
      end
    end

    private

    def call(page: nil, level_of_detail: "reduced", **filters_and_scope_params)
      limit_error = filter_value_limit_error(filters_and_scope_params)
      return limit_error if limit_error

      scope_params = filters_and_scope_params.slice(*scope_param_names)
      filters = filters_and_scope_params.except(*scope_param_names).reverse_merge(default_filters)
      base_scope(**scope_params).bind do |scope|
        items, total = apply_pagination(apply_filters(scope, filters), page)

        Success({ items: items.map { |item| apply_lod(format_item(item), level_of_detail:) }, total: })
      end
    end

    # If the client sends too many (e.g. thousands of) filters, we want to tell that with a proper message instead of a
    # 500 when postgres rejects the large filter
    def filter_value_limit_error(filters)
      name, values = filters.find { |_, list| list.is_a?(Array) && list.size > MAX_FILTER_VALUES }
      return if name.nil?

      Failure("Filter #{name} accepts at most #{MAX_FILTER_VALUES} values, got #{values.size}.")
    end

    def apply_filters(scope, params)
      params.each do |name, value|
        filter_proc = filter_proc_for(name)
        scope = filter_proc.call(scope, value)
      end

      scope
    end

    def filter_proc_for(name)
      self.class.filters[name] || raise(ArgumentError, "Don't know how to handle filter argument called #{name}")
    end

    def apply_pagination(scope, page)
      total = scope.count
      return [scope, total] unless self.class.pagination_enabled?

      page_number = page || 1
      page_size = self.class.page_size

      [scope.offset((page_number - 1) * page_size).limit(page_size), total]
    end

    def apply_lod(item, level_of_detail:)
      return item if level_of_detail == "full" || (condensed_attributes.empty? && condensed_links.empty?)

      hash = item.as_json
      hash.delete_if { |attr| condensed_attributes.exclude?(attr) }
      hash["_links"]&.delete_if { |l| condensed_links.exclude?(l) }
      hash
    end

    ### Methods intended for overwriting in subclasses ###

    # Must return a scope that's used to list items of the given search. The result of this will be passed down
    # to the filtering and pagination.
    def base_scope = raise SubclassResponsibilityError

    # Names of tool call parameters that need to be forwarded to the #base_scope method, if any.
    def scope_param_names = []

    # Hash of default values that filters should assume, if they are not explicitly provided.
    def default_filters = {}

    # Defines formatting of each item returned from the search. Must return something that responds to #as_json.
    def format_item(_item) = raise SubclassResponsibilityError

    # List of attributes that shall be returned in the condensed level-of-detail.
    # If neither #condensed_attributes nor #condensed links are present, only full level-of-detail will be rendered.
    def condensed_attributes = []

    # List of links that shall be returned in the condensed level-of-detail.
    # If neither #condensed_attributes nor #condensed links are present, only full level-of-detail will be rendered.
    def condensed_links = []
  end
end
