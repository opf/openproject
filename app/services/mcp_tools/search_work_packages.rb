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
                        "before showing them to the user. They should not be rendered as 'customFieldN'."

    name "search_work_packages"
    annotations read_only: true, idempotent: true, destructive: false
    enable_pagination

    # Filter values arrive either as a single value or as a list, and null is a meaningful "has none" value for some
    # of them, which Array() would turn into an empty list.
    AS_LIST = ->(value) { value.is_a?(Array) ? value : [value] }

    # Both `version_id` and `target_version_id` filter on the `target_versions`
    # association, which is replacing the legacy `work_packages.version_id`
    # column. `version_id` is kept as a deprecated alias so we no longer query
    # the deprecated column.
    FILTER_ON_TARGET_VERSIONS = lambda do |wps, value|
      ids = AS_LIST.call(value)
      scope = wps.with_target_version(ids.compact)
      ids.any?(nil) ? scope.or(wps.without_target_version) : scope
    end

    # Matches through a subquery rather than a join, because #or refuses to combine a joined relation with
    # `without_labels`.
    FILTER_ON_LABELS = lambda do |wps, value|
      ids = AS_LIST.call(value)
      labeled = wps.where(
        id: Labeling.where(labelable_type: WorkPackage.polymorphic_name, label_id: ids.compact).select(:labelable_id)
      )
      ids.any?(nil) ? labeled.or(wps.without_labels) : labeled
    end

    FILTER_ON_SUBJECT = lambda do |wps, value|
      terms = AS_LIST.call(value).compact_blank
      next wps if terms.empty?

      like = ->(term) { WorkPackage.arel_table[:subject].matches "%#{WorkPackage.sanitize_sql_like(term)}%", nil, false }
      wps.where terms.map(&like).reduce(:or)
    end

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
    filter :label_id, filter_proc: FILTER_ON_LABELS
    filter :subject, filter_proc: FILTER_ON_SUBJECT

    input_schema(
      additionalProperties: false,
      properties: {
        assigned_to_id: {
          type: %w[number array null],
          items: { type: %w[number null] },
          description: "The ID of the user or group that is assigned to this work package. " \
                       "Pass a list to match work packages assigned to any of them. " \
                       "Pass null to search for work packages without an assignee, either alone or in a list."
        },
        author_id: {
          type: %w[number array],
          items: { type: "number" },
          description: "The ID of the user that created this work package. Pass a list to match several authors."
        },
        id: {
          type: %w[string number array],
          items: { type: %w[string number] },
          description: "The identifier of the work package, either the numeric ID or a display id such as PROJ-1. " \
                       "Pass a list to match several work packages in a single call."
        },
        project_id: {
          type: %w[number array],
          items: { type: "number" },
          description: "The ID of the project that this work package belongs to. Pass a list to match several projects."
        },
        status_id: {
          type: %w[number array],
          items: { type: "number" },
          description: "The ID of the work package's status. Pass a list to match several statuses."
        },
        subject: {
          type: %w[string array],
          items: { type: "string" },
          description: "The subject of the work package. Accepts partial subjects, not case-sensitive. " \
                       "Pass a list to match work packages containing any of the terms."
        },
        type_id: {
          type: %w[number array],
          items: { type: "number" },
          description: "The ID of the work package's type. Pass a list to match several types."
        },
        version_id: {
          type: %w[number array null],
          items: { type: %w[number null] },
          description: "Deprecated: use target_version_id instead. Matches work packages whose target versions " \
                       "include this version. Pass a list to match several versions. Pass null to search for work " \
                       "packages without a version, either alone or in a list."
        },
        target_version_id: {
          type: %w[number array null],
          items: { type: %w[number null] },
          description: "The ID of a version the work package targets. Matches work packages whose target " \
                       "versions include this version. Pass a list to match several versions. Pass null to search " \
                       "for work packages without any target version, either alone or in a list."
        },
        label_id: {
          type: %w[number array null],
          items: { type: %w[number null] },
          description: "The ID of a label. Matches work packages carrying this label. Pass a list to match work " \
                       "packages carrying any of the labels. Pass null to search for work packages without any " \
                       "label, either alone or in a list."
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
  end
end
