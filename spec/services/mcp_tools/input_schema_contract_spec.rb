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

require "spec_helper"

# The `mcp` gem validates tool names and call results, and validates arguments only against what the tool itself
# advertises, so divergence from APIv3 or the implementation isn't caught and just fails or gives odd results at
# runtime.
#
# The binding table below states which part of APIv3 a tool exposes. It is deliberately narrower than the API (see e.g.
# https://community.openproject.org/wp/78836). The assertions only check that the advertised schema agrees with that
# declaration and with the tool implementation.
RSpec.describe "MCP tool input schema contract" do # rubocop:disable RSpec/DescribeClass
  # `operations:` are operationIds in docs/api/apiv3/paths. An empty list means the tool intentionally exposes no APIv3
  # operation, instead of nobody having said so.
  #
  # payload binds the tool's `data` argument to an APIv3 schema. `advertised: :opaque` declares that the tool does not
  # list the writable fields. We do this for some tools where that list is just too long and floods the context. But we
  # require that at least it points to another tool that does describe them (`source`). `advertised: :explicit` requires
  # that everything the tool lists is part of that schema.
  let(:bindings) do
    {
      "create_work_package" => { operations: %w[create_work_package],
                                 payload: { model: "work_package_write_model", advertised: :opaque,
                                            source: "get_work_package_form" } },
      "update_work_package" => { operations: %w[update_work_package],
                                 payload: { model: "work_package_patch_model", advertised: :opaque,
                                            source: "get_work_package_form" } },
      "create_work_package_comment" => { operations: %w[create_work_package_activity] },
      "create_work_package_relation" => { operations: %w[create_relation] },
      "update_work_package_relation" => { operations: %w[update_relation] },
      "delete_work_package_relation" => { operations: %w[delete_relation] },
      "get_work_package_form" => { operations: %w[validate_work_package_create_form validate_work_package_update_form] },
      "list_work_package_comments" => { operations: %w[list_work_package_activities] },
      "list_work_package_relations" => { operations: %w[list_relations] },
      "search_work_packages" => { operations: %w[list_work_packages] },
      "search_projects" => { operations: %w[list_projects] },
      "search_versions" => { operations: %w[list_versions] },
      "search_users" => { operations: %w[list_users] },
      "search_labels" => { operations: %w[list_all_labels] },
      "search_portfolios" => { operations: %w[list_portfolios] },
      "search_programs" => { operations: %w[list_programs] },
      "search_custom_field_items" => { operations: %w[get_custom_field_items] },
      "search_custom_fields" => { operations: [], note: "APIv3 has no collection endpoint for custom fields" },
      "current_user" => { operations: [], note: "serves the current_user resource" },
      "list_statuses" => { operations: [], note: "serves the status list resource" },
      "list_types" => { operations: [], note: "serves the type list resource" },
      "create_time_entry" => { operations: %w[create_time_entry], payload: { model: "time_entry_model" } },
      "update_time_entry" => { operations: %w[update_time_entry], payload: { model: "time_entry_model" } },
      "delete_time_entry" => { operations: %w[delete_time_entry] },
      "search_time_entries" => { operations: %w[list_time_entries] }
    }
  end

  # Known contract violations with the work package that owns the fix. A listed gap that stops
  # failing fails this spec too, so the list can only shrink.
  let(:known_gaps) do
    {
      "create_work_package" => { payload_points_at_field_source: "OP-20316" },
      "update_work_package" => { payload_points_at_field_source: "OP-20316" },
      "list_work_package_comments" => { page_is_bounded: "OP-20900",
                                        shared_search_arguments_are_advertised: "OP-21014" },
      "list_work_package_relations" => { shared_search_arguments_are_advertised: "OP-21014" },
      "search_custom_fields" => { page_is_bounded: "OP-20900",
                                  shared_search_arguments_are_advertised: "OP-21014" },
      "search_labels" => { page_is_bounded: "OP-20900", shared_search_arguments_are_advertised: "OP-21014" },
      "search_portfolios" => { page_is_bounded: "OP-20900", shared_search_arguments_are_advertised: "OP-21014" },
      "search_programs" => { page_is_bounded: "OP-20900", shared_search_arguments_are_advertised: "OP-21014" },
      "search_projects" => { page_is_bounded: "OP-20900", shared_search_arguments_are_advertised: "OP-21014" },
      "search_time_entries" => { page_is_bounded: "OP-20900",
                                 shared_search_arguments_are_advertised: "OP-21014" },
      "search_users" => { page_is_bounded: "OP-20900", shared_search_arguments_are_advertised: "OP-21014" },
      "search_versions" => { page_is_bounded: "OP-20900", shared_search_arguments_are_advertised: "OP-21014" },
      "search_work_packages" => { page_is_bounded: "OP-20900" }
    }
  end

  let(:tool_names) { McpTools.all.map(&:name) }
  # Every APIv3 component schema the binding table refers to, resolved once per run. `nil` for a
  # name that no longer exists, which is a binding error rather than a load error.
  let(:documented_models) do
    Hash.new do |cache, name|
      cache[name] = begin
        JsonSchemaLoader.new.load(name)
      rescue Errno::ENOENT
        nil
      end
    end
  end
  let(:operation_ids) do
    Rails.root.glob("docs/api/apiv3/paths/*.yml").flat_map { File.read(it).scan(/^ *operationId: (\S+)/) }.flatten
  end
  let(:json_schema_types) { %w[object array string number integer boolean null] }
  let(:search_tools) { McpTools.all.select { it.ancestors.include?(McpTools::SearchTool) } }

  describe "the binding table" do
    it "covers every registered tool" do
      stale = bindings.keys - tool_names
      expect(stale).to be_empty, "binds tools that are not registered: #{stale.inspect}"

      missing = tool_names - bindings.keys
      expect(missing).to be_empty,
                         "add a binding for #{missing.inspect}, using operations: [] where the tool exposes no APIv3 surface"
    end

    it "resolves every declared operation and payload model" do
      offenders = McpTools.all.filter_map do |tool|
        binding = bindings.fetch(tool.name, {})
        unknown = binding.fetch(:operations, []) - operation_ids
        next "no such operationId(s) in docs/api/apiv3/paths: #{unknown.inspect}" if unknown.any?
        next unless binding[:payload_model] && documented_model(binding[:payload_model]).nil?

        "payload_model #{binding[:payload_model]} is not a schema in docs/api/apiv3/components/schemas"
      end

      expect(offenders).to be_empty, offenders.join("\n")
    end
  end

  describe "the advertised schemas" do
    it "tell the agent where an undocumented payload is described" do
      expect_check :payload_points_at_field_source
    end

    it "expose only payload properties of the bound API model" do
      expect_check :payload_properties_match_model
    end

    it "bound the page argument to values the query can use" do
      expect_check :page_is_bounded
    end

    it "describe every property and use JSON schema types" do
      expect_check :properties_are_described_and_typed
    end

    it "require only properties they document" do
      expect_check :required_properties_are_documented
    end

    it "advertise only arguments the implementation accepts" do
      expect_check :advertised_arguments_are_accepted
    end

    it "offer the shared search arguments uniformly" do
      expect_check :shared_search_arguments_are_advertised
    end
  end

  describe "the registry" do
    it "registers every tool once" do
      duplicated = tool_names.tally.filter_map { |name, count| name if count > 1 }

      expect(duplicated).to be_empty, "registered more than once: #{duplicated.inspect}"
    end

    it "leaves every tool selectable in the admin configuration" do
      McpConfigurationSeeder.new(nil).seed!

      missing = McpTools.all.filter_map do |tool|
        tool.qualified_name if McpConfiguration.find_by(identifier: tool.qualified_name).nil?
      end

      expect(missing).to be_empty,
                         "tools without a McpConfiguration row are never advertised: #{missing.inspect}"
    end
  end

  it "lets the list of known gaps only shrink" do
    obsolete = known_gaps.flat_map do |name, checks|
      checks.filter_map { |check, ticket| "#{name}##{check} (#{ticket})" if problems_for(check).exclude?(name) }
    end

    expect(obsolete).to be_empty, "no longer failing, remove them from known_gaps: #{obsolete.inspect}"
  end

  def expect_check(check)
    offenders = problems_for(check).reject { |name, _| known_gaps.dig(name, check) }

    expect(offenders).to be_empty, offenders.map { |name, problem| "#{name}: #{problem}" }.join("\n")
  end

  def problems_for(check)
    McpTools.all.filter_map do |tool|
      problem = public_send(:"check_#{check}", tool, bindings[tool.name] || {})
      [tool.name, problem] if problem.present?
    end.to_h
  end

  def check_payload_points_at_field_source(tool, binding)
    payload = binding[:payload]
    return if payload.nil? || payload[:advertised] != :opaque

    missing = unadvertised_payload_properties(tool, payload)
    return "advertises every writable property of #{payload[:model]}, drop advertised: :opaque" if missing.empty?

    source = payload[:source]
    return "leaves #{missing.count} payload properties undocumented and names no source" if source.nil?
    return "payload source #{source} is not a registered tool" if tool_names.exclude?(source)

    "does not point at #{source}, where the payload properties are described" if
      tool.default_description.to_s.exclude?(source)
  end

  def check_payload_properties_match_model(tool, binding)
    payload = binding[:payload]
    advertised = payload_properties(tool)
    return if payload.nil? || advertised.empty?

    model_name = payload[:model]
    properties = properties_of(documented_model(model_name))

    (payload_property_problems(advertised, properties, model_name) +
      payload_link_problems(advertised, properties, model_name)).presence
  end

  def payload_property_problems(advertised, properties, model_name)
    advertised.filter_map do |name, definition|
      next "#{name} is not part of #{model_name}" if name != :_links && properties[name].nil?
      next "#{name} has no description" if definition[:description].blank?
      next if name == :_links

      incompatible_type(name, definition, properties[name], model_name)
    end
  end

  def payload_link_problems(advertised, properties, model_name)
    links = properties.dig(:_links, :properties) || {}

    advertised.fetch(:_links, {}).fetch(:properties, {}).filter_map do |link, _|
      "_links.#{link} is not part of #{model_name}" if links[link].nil?
    end
  end

  def payload_properties(tool) = (tool.input_schema&.dig(:properties, :data) || {})[:properties] || {}

  def unadvertised_payload_properties(tool, payload)
    properties_of(documented_model(payload[:model])).keys - payload_properties(tool).keys - [:_links]
  end

  def check_page_is_bounded(tool, _binding)
    return unless tool.respond_to?(:pagination_enabled?) && tool.pagination_enabled?

    page = tool.input_schema&.dig(:properties, :page)
    return "paginates but advertises no page property" if page.nil?

    problems = []
    problems << "page type #{page[:type].inspect} accepts fractional pages" if Array(page[:type]).exclude?("integer")
    problems << "page has no minimum, so page 0 becomes a negative offset" if page[:minimum].to_i < 1
    problems.join(" and ")
  end

  def check_properties_are_described_and_typed(tool, _binding)
    described_properties((tool.input_schema || {})[:properties] || {}, depth: 1).join(", ")
  end

  def check_required_properties_are_documented(tool, _binding)
    schema = tool.input_schema || {}
    missing = missing_required(schema) + missing_required(schema.dig(:properties, :data) || {}).map { "data.#{it}" }

    missing.uniq.join(", ")
  end

  def check_advertised_arguments_are_accepted(tool, _binding)
    accepted = accepted_arguments(tool)
    return if accepted.nil?

    unexpected = (tool.input_schema || {}).fetch(:properties, {}).keys.map(&:to_s) - accepted
    "advertises #{unexpected.inspect}, which #{tool.name}#call does not accept" if unexpected.any?
  end

  def check_shared_search_arguments_are_advertised(tool, _binding)
    return unless tool.ancestors.include?(McpTools::SearchTool)

    advertised = (tool.input_schema || {}).fetch(:properties, {}).keys
    return "paginates without advertising page" if tool.pagination_enabled? && advertised.exclude?(:page)

    "does not advertise level_of_detail, which McpTools::SearchTool#call implements" if
      advertised.exclude?(:level_of_detail)
  end

  # Property paths are followed two levels deep: below that, a missing description costs the agent
  # little, while requiring it would push whole nested API models into the tool descriptions.
  def described_properties(properties, depth:)
    return [] if depth > 2

    properties.flat_map do |name, definition|
      next [] unless definition.is_a?(Hash)

      nested = described_properties(definition[:properties] || {}, depth: depth + 1).map { "#{name}.#{it}" }

      [type_problem(definition), description_problem(definition), *nested].compact
    end
  end

  def type_problem(definition)
    return if definition[:type].nil? || Array(definition[:type]).map(&:to_s).all? { json_schema_types.include?(it) }

    "type #{definition[:type].inspect} is not a JSON schema type"
  end

  def description_problem(definition)
    return if definition[:description].present?

    "has no description"
  end

  def missing_required(schema)
    required = schema[:required]
    return [] if required.blank?

    Array(required).map(&:to_s) - (schema[:properties] || {}).keys.map(&:to_s)
  end

  def incompatible_type(name, advertised, model_property, model_name)
    advertised_types = type_names(advertised)
    model_types = type_names(model_property)
    return if model_types.empty? || advertised_types.empty? || (model_types - advertised_types).empty?
    # TODO: (timfel) accepts number where model says integer, consider tightening
    return if advertised_types.include?("number") && model_types.all? { %w[integer number].include?(it) }

    "#{name} is advertised as #{advertised[:type].inspect}, #{model_types.inspect} in #{model_name}"
  end

  def type_names(definition) = Array(definition&.fetch(:type, nil)).map(&:to_s)

  # The argument names a tool accepts, or nil where it takes arbitrary keywords that cannot be
  # enumerated. For search tools, the filters DSL and the scope parameters are the enumeration.
  def accepted_arguments(tool)
    parameters = tool.instance_method(:call).parameters
    named = parameters.filter_map { |kind, name| name.to_s unless %i[rest keyrest].include?(kind) }
    return named unless parameters.any? { |kind, _| kind == :keyrest }
    return unless tool.respond_to?(:filters)

    (named + tool.filters.keys.map(&:to_s) + scope_param_names(tool)).uniq
  end

  def scope_param_names(tool)
    tool.allocate.send(:scope_param_names).map(&:to_s)
  rescue StandardError
    []
  end

  def properties_of(schema)
    branches = [schema[:properties], *schema.fetch(:allOf, []).filter_map { it[:properties] if it.is_a?(Hash) }]

    branches.compact.reduce({}, :merge)
  end

  def documented_model(name) = documented_models[name]
end
