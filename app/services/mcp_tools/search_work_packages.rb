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
  class SearchWorkPackages < SearchTool
    default_title "Search work packages"
    default_description "Search work packages matching all of the passed input parameters. " \
                        "Parameters not passed are ignored. Results are limited to a maximum " \
                        "of #{page_size} work packages. To get the rest of the results, call the tool again with a " \
                        "page number of 2 or higher. Names of custom fields should be resolved through the corresponding tool " \
                        "before showing them to the user. They should not be rendered as 'customFieldN'. " \
                        "Date filters take dates in the format YYYY-MM-DD and include the given day. " \
                        "Filters on created and updated also accept ISO 8601 date-times, " \
                        "which are read as UTC unless they contain an offset."

    name "search_work_packages"
    annotations read_only: true, idempotent: true, destructive: false
    enable_pagination

    # Both `version_id` and `target_version_id` filter on the `target_versions`
    # association, which is replacing the legacy `work_packages.version_id`
    # column. `version_id` is kept as a deprecated alias so we no longer query
    # the deprecated column.
    FILTER_ON_TARGET_VERSIONS = ->(wps, version_id) {
      version_id.nil? ? wps.without_target_version : wps.with_target_version(version_id)
    }

    DATE_FILTERS = {
      created: :created_at,
      updated: :updated_at,
      start_date: :start_date,
      due_date: :due_date
    }.freeze

    # We can't use subclasses of WorkPackageFilter as filter_class, because they overwrite apply_to badly and rely on using
    # an instantiated Query to be used.
    filter :assigned_to_id
    filter :author_id
    filter :id, filter_proc: ->(wps, v) { wps.where_display_id_in(v) }
    filter :project_id
    filter :status_id
    filter :type_id
    filter :version_id, filter_proc: FILTER_ON_TARGET_VERSIONS
    filter :target_version_id, filter_proc: FILTER_ON_TARGET_VERSIONS
    filter :label_id, filter_proc: ->(wps, label_id) { label_id.nil? ? wps.without_labels : wps.labeled_with(label_id) }
    filter :subject, filter_proc: ->(wps, v) { wps.where("subject ILIKE '%#{OpenProject::SqlSanitization.quoted_sanitized_sql_like(v)}%'") }

    DATE_FILTERS.each do |prefix, column|
      filter :"#{prefix}_since", filter_proc: ->(wps, from) { wps.where(column => from..) }
      filter :"#{prefix}_until", filter_proc: ->(wps, to) { wps.where(column => ..to) }
    end

    input_schema(
      additionalProperties: false,
      properties: {
        level_of_detail: {
          type: :string,
          enum: %w[reduced full],
          description: "Defines how much information is returned per work package. By default a reduced representation " \
                       "is returned, but passing 'full' can return all information."
        },
        assigned_to_id: {
          type: %w[number null],
          description: "The ID of the user or group that is assigned to this work package. " \
                       "Pass null to search for work packages without an assignee."
        },
        author_id: { type: "number", description: "The ID of the user that created this work package." },
        id: { type: %w[string number], description: "The identifier of the work package." },
        project_id: { type: "number", description: "The ID of the project that this work package belongs to." },
        status_id: { type: "number", description: "The ID of the work package's status." },
        subject: {
          type: "string",
          description: "The subject of the work package. Accepts partial subjects, not case-sensitive."
        },
        type_id: { type: "number", description: "The ID of the work package's type." },
        version_id: {
          type: %w[number null],
          description: "Deprecated: use target_version_id instead. Matches work packages whose target versions " \
                       "include this version. Pass null to search for work packages without a version."
        },
        target_version_id: {
          type: %w[number null],
          description: "The ID of a version the work package targets. Matches work packages whose target " \
                       "versions include this version. Pass null to search for work packages without any target version."
        },
        label_id: {
          type: %w[number null],
          description: "The ID of a label. Matches work packages carrying this label. " \
                       "Pass null to search for work packages without any label."
        },
        created_since: {
          type: :string,
          description: "Only work packages created on or after this date (YYYY-MM-DD) or date-time (ISO 8601)."
        },
        created_until: {
          type: :string,
          description: "Only work packages created on or before this date (YYYY-MM-DD) or date-time (ISO 8601)."
        },
        updated_since: {
          type: :string,
          description: "Only work packages last updated on or after this date (YYYY-MM-DD) or date-time (ISO 8601)."
        },
        updated_until: {
          type: :string,
          description: "Only work packages last updated on or before this date (YYYY-MM-DD) or date-time (ISO 8601)."
        },
        start_date_since: {
          type: :string,
          format: :date,
          description: "Only work packages with a start date on or after this date (YYYY-MM-DD)."
        },
        start_date_until: {
          type: :string,
          format: :date,
          description: "Only work packages with a start date on or before this date (YYYY-MM-DD)."
        },
        due_date_since: {
          type: :string,
          format: :date,
          description: "Only work packages with a finish date on or after this date (YYYY-MM-DD)."
        },
        due_date_until: {
          type: :string,
          format: :date,
          description: "Only work packages with a finish date on or before this date (YYYY-MM-DD)."
        }
      }
    )

    output_filter McpOutputFilters::RemoveFormattableHtml.new
    output_filter McpOutputFilters::RemoveWorkPackageActionLinks.new

    def base_scope
      Success(WorkPackage.visible)
    end

    def format_item(item)
      API::V3::WorkPackages::WorkPackageRepresenter.create(item, current_user:)
    end

    def condensed_attributes
      @condensed_attributes ||= %w[
        _links
        id
        displayId
        subject
        lockVersion
        date
        startDate
        dueDate
        derivedStartDate
        derivedDueDate
        createdAt
        updatedAt
      ].to_set
    end

    def condensed_links
      @condensed_links ||= %w[
        project
        status
        type
        author
        assignee
      ].to_set
    end

    private

    def call(**params)
      parse_date_filters(params).bind { |parsed_params| super(**parsed_params) }
    end

    def parse_date_filters(params)
      DATE_FILTERS.reduce(Success(params)) do |result, (prefix, column)|
        result.bind { |parsed_params| parse_date_range(parsed_params, prefix, column) }
      end
    end

    def parse_date_range(params, prefix, column)
      since_key = :"#{prefix}_since"
      until_key = :"#{prefix}_until"
      from = lower_bound(params[since_key], since_key, column)
      to = upper_bound(params[until_key], until_key, column)
      return Failure("#{since_key} must not be after #{until_key}.") if from && to && from > to

      Success(params.merge({ since_key => from, until_key => to }.compact))
    rescue API::Errors::PropertyFormatError => e
      Failure(e.message)
    end

    def lower_bound(value, key, column)
      return if value.nil?
      return parse_date(value, key) unless timestamp_column?(column)
      return parse_datetime(value, key) if datetime?(value)

      parse_date(value, key).in_time_zone(current_user.time_zone)
    end

    def upper_bound(value, key, column)
      return if value.nil?
      return parse_date(value, key) unless timestamp_column?(column)
      return end_of_millisecond(parse_datetime(value, key)) if datetime?(value)

      parse_date(value, key).in_time_zone(current_user.time_zone).end_of_day
    end

    def datetime?(value) = value.match?(/\dT\d/i)

    def parse_date(value, key)
      API::V3::Utilities::DateTimeFormatter.parse_date(value, key.to_s)
    end

    def parse_datetime(value, key)
      API::V3::Utilities::DateTimeFormatter.parse_datetime(value, key.to_s).to_time
    end

    # APIv3 renders timestamps with millisecond precision, so a bound copied from a response must include that whole millisecond.
    def end_of_millisecond(time)
      time.change(usec: time.usec - (time.usec % 1000) + 999)
    end

    def timestamp_column?(column)
      WorkPackage.type_for_attribute(column).type == :datetime
    end
  end
end
