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

class Queries::WorkPackages::Selects::PropertySelect < Queries::WorkPackages::Selects::WorkPackageSelect
  def caption
    WorkPackage.human_attribute_name(name)
  end

  class_attribute :property_selects

  def self.due_date_sortable(query)
    date = "#{WorkPackage.table_name}.due_date"
    return date unless query&.sort_criteria&.include?(%w[due_date desc]) && status_report_listing?(query)

    ["#{date} IS NOT NULL", date]
  end

  def self.status_report_listing?(query)
    return false unless query.project&.module_enabled?(:status_reporting)

    filter = query.find_active_filter(:type_id)
    filter&.operator == "=" && filter.values.one? && filter.value_objects.one?(&:status_report?)
  end

  def self.versions_sortable(kind)
    [
      <<~SQL.squish,
        (SELECT STRING_AGG(LOWER(v.name), ' ' ORDER BY LOWER(v.name), wpv.version_id)
           FROM work_package_versions wpv
           INNER JOIN versions v ON v.id = wpv.version_id
          WHERE wpv.work_package_id = work_packages.id AND wpv.kind = '#{kind}')
      SQL
      versions_groupable(kind)
    ]
  end

  def self.versions_groupable(kind)
    <<~SQL.squish
      (SELECT STRING_AGG(wpv.version_id::text, '.' ORDER BY LOWER(v.name), wpv.version_id)
         FROM work_package_versions wpv
         INNER JOIN versions v ON v.id = wpv.version_id
        WHERE wpv.work_package_id = work_packages.id AND wpv.kind = '#{kind}')
    SQL
  end

  def self.categories_sortable
    [
      <<~SQL.squish,
        (SELECT STRING_AGG(LOWER(c.name), ' ' ORDER BY LOWER(c.name), c.id)
           FROM work_package_categories wpc
           INNER JOIN categories c ON c.id = wpc.category_id
          WHERE wpc.work_package_id = work_packages.id)
      SQL
      categories_groupable
    ]
  end

  def self.categories_groupable
    <<~SQL.squish
      (SELECT STRING_AGG(c.id::text, '.' ORDER BY LOWER(c.name), c.id)
         FROM work_package_categories wpc
         INNER JOIN categories c ON c.id = wpc.category_id
        WHERE wpc.work_package_id = work_packages.id)
    SQL
  end

  def self.labels_sortable
    [
      <<~SQL.squish,
        (SELECT STRING_AGG(LOWER(l.name), ' ' ORDER BY LOWER(l.name), l.id)
           FROM labelings lg
           INNER JOIN labels l ON l.id = lg.label_id
          WHERE lg.labelable_id = work_packages.id AND lg.labelable_type = 'WorkPackage')
      SQL
      labels_groupable
    ]
  end

  def self.labels_groupable
    <<~SQL.squish
      (SELECT STRING_AGG(l.id::text, '.' ORDER BY LOWER(l.name), l.id)
         FROM labelings lg
         INNER JOIN labels l ON l.id = lg.label_id
        WHERE lg.labelable_id = work_packages.id AND lg.labelable_type = 'WorkPackage')
    SQL
  end

  self.property_selects = {
    id: {
      sortable: ->(_query = nil) {
        if Setting::WorkPackageIdentifier.semantic?
          ["#{Project.table_name}.identifier", "#{WorkPackage.table_name}.sequence_number"]
        else
          "#{WorkPackage.table_name}.id"
        end
      },
      groupable: false
    },
    project: {
      association: "project",
      sortable: "name",
      groupable: "#{WorkPackage.table_name}.project_id"
    },
    subject: {
      sortable: "#{WorkPackage.table_name}.subject"
    },
    type: {
      association: "type",
      sortable: "position",
      groupable: "#{WorkPackage.table_name}.type_id"
    },
    parent: {
      association: "ancestors_relations",
      sortable: false
    },
    status: {
      association: "status",
      sortable: "position",
      highlightable: true,
      groupable: "#{WorkPackage.table_name}.status_id"
    },
    priority: {
      association: "priority",
      sortable: "position",
      default_order: "desc",
      highlightable: true,
      groupable: "#{WorkPackage.table_name}.priority_id"
    },
    author: {
      association: "author",
      sortable: %w(lastname firstname id),
      groupable: "#{WorkPackage.table_name}.author_id"
    },
    reporter: {
      association: "reporter",
      sortable: %w(lastname firstname id),
      groupable: "#{WorkPackage.table_name}.reporter_id"
    },
    assigned_to: {
      association: "assigned_to",
      sortable: %w(lastname firstname id),
      groupable: "#{WorkPackage.table_name}.assigned_to_id"
    },
    responsible: {
      association: "responsible",
      sortable: %w(lastname firstname id),
      groupable: "#{WorkPackage.table_name}.responsible_id"
    },
    updated_at: {
      sortable: "#{WorkPackage.table_name}.updated_at",
      default_order: "desc"
    },
    category: {
      if: -> { !Setting::WorkPackageMultipleCategories.active? },
      stored_as: :categories,
      group_by_class_name: "Category",
      value_method: :effective_category,
      sortable: <<~SQL.squish,
        (SELECT LOWER(c.name)
           FROM work_package_categories wpc
           INNER JOIN categories c ON c.id = wpc.category_id
          WHERE wpc.work_package_id = work_packages.id
          ORDER BY LOWER(c.name), c.id
          LIMIT 1)
      SQL
      groupable: <<~SQL.squish
        (SELECT c.id
           FROM work_package_categories wpc
           INNER JOIN categories c ON c.id = wpc.category_id
          WHERE wpc.work_package_id = work_packages.id
          ORDER BY LOWER(c.name), c.id
          LIMIT 1)
      SQL
    },
    categories: {
      if: -> { Setting::WorkPackageMultipleCategories.active? },
      sortable: categories_sortable,
      groupable: categories_groupable
    },
    version: {
      if: -> { !Setting::WorkPackageMultipleVersions.active? },
      stored_as: :target_versions,
      group_by_class_name: "Version",
      # The lowest-id target version represents the work package, matching the
      # version_id mirror column and the cost report's single-version join;
      # the sort key is that version's name.
      value_method: :lowest_target_version,
      sortable: <<~SQL.squish,
        (SELECT LOWER(v.name)
           FROM work_package_versions wpv
           INNER JOIN versions v ON v.id = wpv.version_id
          WHERE wpv.work_package_id = work_packages.id AND wpv.kind = 'target'
          ORDER BY wpv.version_id
          LIMIT 1)
      SQL
      groupable: <<~SQL.squish
        (SELECT MIN(wpv.version_id)
           FROM work_package_versions wpv
          WHERE wpv.work_package_id = work_packages.id AND wpv.kind = 'target')
      SQL
    },
    target_versions: {
      if: -> { Setting::WorkPackageMultipleVersions.active? },
      sortable: versions_sortable("target"),
      groupable: versions_groupable("target")
    },
    observed_in_versions: {
      sortable: versions_sortable("observed_in"),
      groupable: versions_groupable("observed_in")
    },
    start_date: {
      sortable: "#{WorkPackage.table_name}.start_date"
    },
    due_date: {
      highlightable: true,
      sortable: method(:due_date_sortable)
    },
    estimated_hours: {
      sortable: "#{WorkPackage.table_name}.estimated_hours",
      summable: true
    },
    remaining_hours: {
      sortable: "#{WorkPackage.table_name}.remaining_hours",
      summable: true
    },
    spent_hours: {
      sortable: false,
      summable: false
    },
    done_ratio_for_weighted_average: {
      if: -> { WorkPackage.work_weighted_average_mode? },
      name: :done_ratio,
      sortable: "#{WorkPackage.table_name}.done_ratio",
      groupable: true,
      summable: true,
      summable_select: <<~SQL.squish,
        CASE
          WHEN estimated_hours IS NULL OR remaining_hours IS NULL OR estimated_hours <= 0 THEN NULL
          WHEN remaining_hours <= 0 THEN 100
          WHEN remaining_hours <= estimated_hours * 0.01 THEN 99
          WHEN remaining_hours >= estimated_hours THEN 0
          WHEN remaining_hours >= estimated_hours * 0.99 THEN 1
          ELSE ROUND( ((1 - (remaining_hours / estimated_hours)) * 100)::numeric )::integer
        END as done_ratio
      SQL
      summable_work_packages_select: false
    },
    done_ratio_for_simple_average: {
      if: -> { WorkPackage.simple_average_mode? },
      name: :done_ratio,
      sortable: "#{WorkPackage.table_name}.done_ratio",
      groupable: true,
      summable: true,
      summable_select: <<~SQL.squish,
        CASE
          WHEN done_ratio_count = 0 THEN NULL
          WHEN done_ratio >= done_ratio_count * 100 THEN 100
          WHEN done_ratio >= done_ratio_count * 99 THEN 99
          WHEN done_ratio <= 0 THEN 0
          WHEN done_ratio <= done_ratio_count THEN 1
          ELSE ROUND(done_ratio::numeric / done_ratio_count)::integer
        END as done_ratio
      SQL
      summable_work_packages_count_select: true
    },
    created_at: {
      sortable: "#{WorkPackage.table_name}.created_at",
      default_order: "desc"
    },
    duration: {
      sortable: "#{WorkPackage.table_name}.duration"
    },
    shared_with_users: {
      sortable: false,
      groupable: false
    },
    labels: {
      sortable: labels_sortable,
      groupable: labels_groupable
    }
  }

  def self.instances(_context = nil)
    active_selects = property_selects.select { |_, options| active_entry?(options) }
    active_selects.filter_map do |default_name, options|
      name = options[:name] || default_name
      new(name, options.without(:if, :name, :stored_as))
    end
  end

  def self.stored_name(name)
    return name if name.nil?

    entry = property_selects.find { |key, options| offered_name_of(key, options).to_s == name.to_s }
    return name unless entry

    entry.last[:stored_as]&.to_s || name
  end

  def self.offered_name(name)
    return name if name.nil?

    stored = stored_name(name)
    entry = property_selects.find do |key, options|
      stored_name_of(key, options).to_s == stored.to_s && active_entry?(options)
    end
    return name unless entry

    offered = offered_name_of(*entry)
    offered.to_s == name.to_s ? name : offered.to_s
  end

  def self.active_entry?(options)
    condition = options[:if]
    condition.nil? || condition.call
  end

  def self.stored_name_of(key, options)
    options[:stored_as] || options[:name] || key
  end

  def self.offered_name_of(key, options)
    options[:name] || key
  end
  private_class_method :active_entry?, :stored_name_of, :offered_name_of
end
