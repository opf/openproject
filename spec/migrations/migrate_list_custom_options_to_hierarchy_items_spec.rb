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
require Rails.root.join("db/migrate/20261209083110_migrate_list_custom_options_to_hierarchy_items")

RSpec.describe MigrateListCustomOptionsToHierarchyItems, type: :model do
  subject(:migrate_up) { ActiveRecord::Migration.suppress_messages { described_class.migrate(:up) } }

  before do
    ActiveRecord::Migration.suppress_messages do
      ActiveRecord::Migration.remove_index :hierarchical_items, :legacy_option_id
      ActiveRecord::Migration.remove_column :hierarchical_items, :legacy_option_id
      ActiveRecord::Migration.remove_column :hierarchical_items, :default_value
      ActiveRecord::Migration.add_reference :custom_field_project_specific_value_restrictions, :custom_option
      ActiveRecord::Migration.change_column_null :custom_field_project_specific_value_restrictions,
                                                 :hierarchy_item_id, true
    end
    CustomField::Hierarchy::Item.reset_column_information
    CustomField::ProjectSpecificValueRestriction.reset_column_information

    stub_const("MigrationCustomOption", Class.new(ApplicationRecord) { self.table_name = "custom_options" })
  end

  after do
    CustomField::Hierarchy::Item.reset_column_information
    CustomField::ProjectSpecificValueRestriction.reset_column_information
  end

  let(:project) { create(:project) }
  let(:other_project) { create(:project) }

  let(:list_field) do
    create(:string_project_custom_field).tap { CustomField.where(id: it.id).update_all(field_format: "list") }
  end
  let(:hierarchy_field) do
    create(:string_project_custom_field).tap do |field|
      CustomField.where(id: field.id).update_all(field_format: "hierarchy")
      CustomField::Hierarchy::Item.create!(custom_field: field)
    end
  end

  let!(:low) { MigrationCustomOption.create!(custom_field_id: list_field.id, value: "Low", position: 1) }
  let!(:medium) do
    MigrationCustomOption.create!(custom_field_id: list_field.id, value: "Medium", position: 2, default_value: true)
  end
  let!(:high) { MigrationCustomOption.create!(custom_field_id: list_field.id, value: "High", position: 3) }

  let(:root) { CustomField::Hierarchy::Item.find_by!(custom_field_id: list_field.id, parent_id: nil) }
  let(:items) { root.children.order(:sort_order) }
  let(:item_for) { ->(option) { CustomField::Hierarchy::Item.find_by!(legacy_option_id: option.id) } }

  it "creates a root for every list field and an item for every option" do
    migrate_up

    expect(items.map { it.attributes.slice("label", "sort_order", "default_value", "legacy_option_id", "project_id") })
      .to eq([
               { "label" => "Low", "sort_order" => 0, "default_value" => false,
                 "legacy_option_id" => low.id, "project_id" => nil },
               { "label" => "Medium", "sort_order" => 1, "default_value" => true,
                 "legacy_option_id" => medium.id, "project_id" => nil },
               { "label" => "High", "sort_order" => 2, "default_value" => false,
                 "legacy_option_id" => high.id, "project_id" => nil }
             ])
  end

  it "gives every item a higher id than any option" do
    other_list_field = create(:string_project_custom_field)
    CustomField.where(id: other_list_field.id).update_all(field_format: "list")
    MigrationCustomOption.create!(custom_field_id: other_list_field.id, value: "Elsewhere", position: 1)

    migrate_up

    expect(CustomField::Hierarchy::Item.where(id: [root.id, *items.ids]).minimum(:id))
      .to be > MigrationCustomOption.maximum(:id)
  end

  it "links the items into the closure tree" do
    migrate_up

    expect(root.reload).to have_attributes(children_count: 3)
    expect(root.self_and_descendants.map(&:label)).to eq([nil, "Low", "Medium", "High"])
    expect(items.map { it.root.id }).to all(eq(root.id))
  end

  it "fills the position cache in option order" do
    medium.update_column(:position, 5)

    migrate_up

    expect(root.descendants.reorder(:position_cache).map(&:label)).to eq(%w[Low High Medium])
  end

  it "points custom values and journals at the items" do
    custom_value = create(:custom_value, custom_field: list_field, customized: project)
    custom_value.update_column(:value, low.id.to_s)
    journal = create(:journal_customizable_journal, journal: create(:work_package).journals.last,
                                                    custom_field_id: list_field.id, value: high.id.to_s)

    migrate_up

    expect(custom_value.reload.value).to eq(item_for.(low).id.to_s)
    expect(journal.reload.value).to eq(item_for.(high).id.to_s)
  end

  it "points automation actions of list fields at the items" do
    automation = create(:automation, :with_button_trigger)
    action_ids = Automations::Actions::Base.insert_all!(
      [
        { automation_id: automation.id, custom_field_id: list_field.id,
          type: "Automations::Actions::CustomField::ForAssociated", options: { "values" => [high.id, 9999] } },
        { automation_id: automation.id, custom_field_id: hierarchy_field.id,
          type: "Automations::Actions::CustomField::ForAssociated", options: { "values" => [low.id] } }
      ]
    ).pluck("id")

    migrate_up

    expect(Automations::Actions::Base.where(id: action_ids).order(:id).pluck(:options))
      .to eq([{ "values" => [item_for.(high).id, 9999] }, { "values" => [low.id] }])
  end

  it "leaves values of other fields alone, even when they equal an option id" do
    custom_value = create(:custom_value, custom_field: hierarchy_field, customized: project)
    custom_value.update_column(:value, low.id.to_s)

    migrate_up

    expect(custom_value.reload.value).to eq(low.id.to_s)
    expect(CustomField::Hierarchy::Item.where(custom_field_id: hierarchy_field.id).count).to eq(1)
  end

  it "keeps project specific options and moves their restrictions to the items" do
    project_option = MigrationCustomOption.create!(custom_field_id: list_field.id, project_id: project.id,
                                                   value: "Urgent", position: 4)
    restriction = CustomField::ProjectSpecificValueRestriction.create!(
      project:, custom_field_id: list_field.id, custom_option_id: low.id, restriction: "block"
    )

    migrate_up

    expect(item_for.(project_option)).to have_attributes(label: "Urgent", project_id: project.id, parent_id: root.id)
    expect(restriction.reload).to have_attributes(custom_option_id: nil, hierarchy_item_id: item_for.(low).id)
  end

  it "suffixes labels that clash among siblings, ignoring case" do
    duplicate = MigrationCustomOption.create!(custom_field_id: list_field.id, value: "low", position: 4)
    in_project = MigrationCustomOption.create!(custom_field_id: list_field.id, project_id: project.id,
                                               value: "LOW", position: 5)
    in_other_project = MigrationCustomOption.create!(custom_field_id: list_field.id, project_id: other_project.id,
                                                     value: "Low", position: 6)
    shared = MigrationCustomOption.create!(custom_field_id: list_field.id, project_id: project.id,
                                           value: "Shared", position: 7)
    shared_elsewhere = MigrationCustomOption.create!(custom_field_id: list_field.id, project_id: other_project.id,
                                                     value: "Shared", position: 8)

    migrate_up

    expect(item_for.(low).label).to eq("Low")
    expect(item_for.(duplicate).label).to eq("low (2)")
    expect(item_for.(in_project).label).to eq("LOW (3)")
    expect(item_for.(in_other_project).label).to eq("Low (3)")
    expect(item_for.(shared).label).to eq("Shared")
    expect(item_for.(shared_elsewhere).label).to eq("Shared")
  end

  it "turns hierarchy fields into lists without touching their items" do
    item = create(:hierarchy_item, parent: hierarchy_field.hierarchy_root, label: "Nested")
    weighted_field = create(:string_project_custom_field)
    CustomField.where(id: weighted_field.id).update_all(field_format: "weighted_item_list")

    migrate_up

    expect(hierarchy_field.reload.field_format).to eq("list")
    expect(hierarchy_field.hierarchy_root.children).to contain_exactly(item)
    expect(weighted_field.reload.field_format).to eq("weighted_item_list")
  end

  it "indexes the legacy option ids" do
    migrate_up

    expect(ActiveRecord::Base.connection.index_exists?(:hierarchical_items, :legacy_option_id, unique: true))
      .to be(true)
  end
end
