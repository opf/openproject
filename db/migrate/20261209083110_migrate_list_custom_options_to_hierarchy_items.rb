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

# The custom_options table is left in place and can be dropped in a later release.
class MigrateListCustomOptionsToHierarchyItems < ActiveRecord::Migration[8.1]
  def up
    change_table :hierarchical_items, bulk: true do |t|
      t.boolean :default_value, null: false, default: false
      t.bigint :legacy_option_id
    end

    advance_item_ids_past_option_ids
    create_roots
    copy_options_to_items
    add_closure_rows
    count_children
    rewrite_values
    rewrite_automation_actions
    move_value_restrictions
    rebuild_position_caches
    merge_hierarchy_fields_into_lists

    add_index :hierarchical_items, :legacy_option_id, unique: true, where: "legacy_option_id IS NOT NULL"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private

  # Saved queries and API clients refer to options by bare id. Item ids above every option id
  # ever issued keep both id spaces apart, so a bare id names either an option or an item.
  def advance_item_ids_past_option_ids
    execute <<~SQL.squish
      SELECT setval('hierarchical_items_id_seq',
                    GREATEST((SELECT last_value FROM hierarchical_items_id_seq),
                             (SELECT last_value FROM custom_options_id_seq),
                             (SELECT COALESCE(MAX(id), 0) FROM custom_options)))
    SQL
  end

  def create_roots
    execute <<~SQL.squish
      INSERT INTO hierarchical_items (custom_field_id, created_at, updated_at)
      SELECT id, NOW(), NOW()
      FROM custom_fields
      WHERE field_format = 'list'
    SQL
  end

  # Item labels are unique among siblings, ignoring case. A project's item also clashes with
  # global items, but not with other projects' items.
  def copy_options_to_items
    execute <<~SQL.squish
      WITH ranked_options AS (
        SELECT co.*,
               ROW_NUMBER() OVER (PARTITION BY co.custom_field_id
                                  ORDER BY co.position NULLS LAST, co.id) - 1 AS sort_order,
               ROW_NUMBER() OVER (PARTITION BY co.custom_field_id, LOWER(co.value), co.project_id
                                  ORDER BY co.position NULLS LAST, co.id) AS rank_in_scope,
               COUNT(*) FILTER (WHERE co.project_id IS NULL)
                 OVER (PARTITION BY co.custom_field_id, LOWER(co.value)) AS global_namesakes
        FROM custom_options co
      ),
      labeled_options AS (
        SELECT *,
               CASE WHEN project_id IS NULL THEN rank_in_scope
                    ELSE global_namesakes + rank_in_scope
               END AS duplicate_rank
        FROM ranked_options
      )
      INSERT INTO hierarchical_items
        (parent_id, sort_order, label, default_value, project_id, legacy_option_id, created_at, updated_at)
      SELECT root.id,
             o.sort_order,
             CASE WHEN o.duplicate_rank = 1 THEN o.value ELSE o.value || ' (' || o.duplicate_rank || ')' END,
             COALESCE(o.default_value, false),
             o.project_id,
             o.id,
             COALESCE(o.created_at, NOW()),
             COALESCE(o.updated_at, NOW())
      FROM labeled_options o
      JOIN hierarchical_items root ON root.custom_field_id = o.custom_field_id AND root.parent_id IS NULL
      JOIN custom_fields cf ON cf.id = o.custom_field_id AND cf.field_format = 'list'
    SQL
  end

  def add_closure_rows
    execute <<~SQL.squish
      INSERT INTO hierarchical_item_hierarchies (ancestor_id, descendant_id, generations)
      SELECT root.id, root.id, 0
      FROM hierarchical_items root
      JOIN custom_fields cf ON cf.id = root.custom_field_id AND cf.field_format = 'list'
      UNION ALL
      SELECT id, id, 0
      FROM hierarchical_items
      WHERE legacy_option_id IS NOT NULL
      UNION ALL
      SELECT parent_id, id, 1
      FROM hierarchical_items
      WHERE legacy_option_id IS NOT NULL
    SQL
  end

  def count_children
    execute <<~SQL.squish
      UPDATE hierarchical_items root
      SET children_count = (SELECT COUNT(*) FROM hierarchical_items item WHERE item.parent_id = root.id)
      FROM custom_fields cf
      WHERE cf.id = root.custom_field_id AND cf.field_format = 'list'
    SQL
  end

  def rewrite_values
    %w[custom_values customizable_journals].each do |table|
      execute <<~SQL.squish
        UPDATE #{table} v
        SET value = item.id::text
        FROM hierarchical_items item
        JOIN hierarchical_items root ON root.id = item.parent_id
        WHERE v.custom_field_id = root.custom_field_id
          AND v.value = item.legacy_option_id::text
      SQL
    end
  end

  def rewrite_automation_actions
    execute <<~SQL.squish
      UPDATE automation_actions a
      SET options = jsonb_set(a.options, '{values}', (
        SELECT COALESCE(jsonb_agg(COALESCE(to_jsonb(item.id), v.value) ORDER BY v.position), '[]'::jsonb)
        FROM jsonb_array_elements(a.options -> 'values') WITH ORDINALITY AS v(value, position)
        LEFT JOIN hierarchical_items root
          ON root.custom_field_id = a.custom_field_id AND root.parent_id IS NULL
        LEFT JOIN hierarchical_items item
          ON item.parent_id = root.id AND item.legacy_option_id::text = v.value #>> '{}'
      ))
      FROM custom_fields cf
      WHERE cf.id = a.custom_field_id
        AND cf.field_format = 'list'
        AND jsonb_typeof(a.options -> 'values') = 'array'
    SQL
  end

  def move_value_restrictions
    execute <<~SQL.squish
      UPDATE custom_field_project_specific_value_restrictions r
      SET hierarchy_item_id = item.id, custom_option_id = NULL
      FROM hierarchical_items item
      WHERE item.legacy_option_id = r.custom_option_id
    SQL
  end

  def rebuild_position_caches
    CustomField::Hierarchy::Item.reset_column_information

    CustomField::Hierarchy::Item
      .where(parent_id: nil, custom_field: CustomField.where(field_format: "list"))
      .find_each do |root|
        CustomFields::Hierarchy::Items::RebuildPositionCacheService
          .new(user: User.system, model: root, contract_class: EmptyContract)
          .call
      end
  end

  def merge_hierarchy_fields_into_lists
    execute "UPDATE custom_fields SET field_format = 'list' WHERE field_format = 'hierarchy'"
  end
end
