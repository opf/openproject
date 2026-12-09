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

FactoryBot.define do
  trait :activatable_on_types do
    transient do
      types { [] }
    end

    after(:create) do |custom_field, evaluator|
      next if evaluator.types.empty?

      variants = evaluator.types.map { |type| type.is_a?(TypeVariant) ? type : type.default_variant }
      variants.each { |variant| variant.custom_field_ids |= [custom_field.id] }
    end
  end

  factory :custom_field do
    transient do
      # These values are used internally to customize the custom field name
      # when using traits. They are not meant to be set externally.
      _format_name do
        [
          multi_value ? "multi-" : nil,
          field_format
        ].compact.join
      end
      _type_name { instance.class.name.underscore.humanize(capitalize: false) }
    end
    sequence(:name) do |n, _e|
      [_format_name, _type_name, n.to_s].join(" ").capitalize
    end
    regexp { "" }
    is_required { false }
    min_length { false }
    default_value { "" }
    max_length { false }
    admin_only { false }
    field_format { "bool" }

    after(:create) do
      # As the request store keeps track of the created custom fields
      RequestStore.store.delete_if { |key, _| key.to_s.include?("_custom_fields") }
    end

    trait :is_for_all do
      is_for_all { true }
    end

    trait :admin_only do
      admin_only { true }
    end

    trait :has_comment do
      has_comment { true }
    end

    trait :multi_value do
      multi_value { true }
    end

    trait :boolean do
      _format_name { "boolean" }
      field_format { "bool" }
    end

    trait :string do
      field_format { "string" }
    end

    trait :text do
      field_format { "text" }
    end

    trait :integer do
      _format_name { "integer" }
      field_format { "int" }
    end

    trait :calculated_value do
      field_format { "calculated_value" }
      formula { "2 + 2" }
    end

    trait :float do
      field_format { "float" }
    end

    trait :date do
      field_format { "date" }
    end

    trait :datetime do
      field_format { "datetime" }
    end

    trait :list do
      transient do
        possible_values { %w[A B C D E F G] }
        default_option { nil }
        default_options { nil }
      end
      field_format { "list" }
      multi_value { false }
      hierarchy_root { CustomField::Hierarchy::Item.new(custom_field: instance) }

      after(:create) do |custom_field, evaluator|
        defaults = Array(evaluator.default_options || evaluator.default_option)
        unknown_defaults = defaults - evaluator.possible_values
        if unknown_defaults.any?
          raise "Default options #{unknown_defaults.inspect} not found in #{evaluator.possible_values.inspect}"
        end

        evaluator.possible_values.each do |label|
          create(:hierarchy_item, parent: custom_field.hierarchy_root, label:, default_value: defaults.include?(label))
        end
      end
    end

    trait :multi_list do
      list
      multi_value
    end

    trait :version do
      field_format { "version" }
    end

    trait :multi_version do
      field_format { "version" }
      multi_value
    end

    trait :user do
      field_format { "user" }
    end

    trait :multi_user do
      field_format { "user" }
      multi_value
    end

    trait :link do
      field_format { "link" }
    end

    trait :hierarchy do
      field_format { "list" }
      hierarchy_root { CustomField::Hierarchy::Item.create!(custom_field: instance) }
    end

    trait :multi_hierarchy do
      hierarchy
      multi_value
    end

    trait :weighted_item_list do
      field_format { "weighted_item_list" }
      hierarchy_root { CustomField::Hierarchy::Item.create!(custom_field: instance) }
    end

    trait :project_specific_allowlist do
      project_specific_value_restriction { "allow" }
    end

    trait :project_specific_blocklist do
      project_specific_value_restriction { "block" }
    end

    factory :project_custom_field, class: "ProjectCustomField" do
      project_custom_field_section

      transient do
        projects { [] }
      end

      # Enable the custom_field for the given projects
      after(:create) do |custom_field, evaluator|
        projects = Array(evaluator.projects)
        next if projects.blank?

        projects.each do |project|
          unless project.project_custom_fields.include?(custom_field)
            create(:project_custom_field_project_mapping, project:, project_custom_field: custom_field)
          end
        end
      end

      %w[
        boolean
        calculated_value
        date
        float
        hierarchy multi_hierarchy
        integer
        link
        list multi_list
        weighted_item_list
        string
        text
        user multi_user
        version multi_version
      ].each do |trait|
        factory :"#{trait}_project_custom_field", traits: [trait]
      end
    end

    factory :user_custom_field, class: "UserCustomField" do
      user_custom_field_section
    end

    factory :group_custom_field, class: "GroupCustomField"

    factory :wp_custom_field, class: "WorkPackageCustomField" do
      _type_name { "WP custom field" }
      is_filter { true }

      activatable_on_types

      %w[
        boolean
        date
        float
        hierarchy multi_hierarchy
        integer
        link
        list multi_list
        weighted_item_list
        string
        text
        user multi_user
        version multi_version
      ].each do |trait|
        factory :"#{trait}_wp_custom_field", traits: [trait]
      end
    end

    factory :issue_custom_field, class: "WorkPackageCustomField" do
      _type_name { "issue custom field" }

      activatable_on_types
    end

    factory :time_entry_custom_field, class: "TimeEntryCustomField" do
      field_format { "text" }
    end

    factory :version_custom_field, class: "VersionCustomField" do
      field_format { "text" }
    end
  end
end
