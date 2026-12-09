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

module DevelopmentData
  class CustomFieldsSeeder < Seeder
    def seed_data!
      CustomField.transaction do
        print_status "    ↳ Creating custom fields..."
        cfs = create_cfs!

        print_status "    ↳ Creating types for linking CFs"
        create_types!(cfs)
      end
    end

    def all_cfs
      %w(string text date datetime list multilist int intrange float floatrange bool user version)
    end

    def create_types!(cfs)
      extend_group(FactoryBot.create(:type, name: "All CFS"), cfs.reject(&:is_required))
      extend_group(FactoryBot.create(:type, name: "Required CF"), cfs.select(&:is_required))
    end

    def create_cfs!
      cfs = []

      # create some custom fields and add them to the project
      (all_cfs - %w(list multilist intrange floatrange)).each do |type|
        cfs << CustomField.create!(name: "CF DEV #{type}",
                                   type: "WorkPackageCustomField",
                                   is_required: false,
                                   field_format: type)
      end

      cfs << create_list_cf!(name: "CF DEV list",
                             is_required: false,
                             type: "WorkPackageCustomField",
                             labels: ["A", "B", "C"])

      cfs << create_list_cf!(name: "CF DEV multilist",
                             type: "WorkPackageCustomField",
                             is_required: false,
                             multi_value: true,
                             labels: ["Foo", "Bar", "Bla"])

      cfs << CustomField.create!(name: "CF DEV required text",
                                 type: "WorkPackageCustomField",
                                 is_required: true,
                                 field_format: "text")

      cfs << CustomField.create!(name: "CF DEV intrange",
                                 type: "WorkPackageCustomField",
                                 min_value: 10,
                                 max_value: 99999,
                                 field_format: "int")

      cfs << CustomField.create!(name: "CF DEV floatrange",
                                 type: "WorkPackageCustomField",
                                 min_value: -1.5,
                                 max_value: 10.25,
                                 field_format: "float")

      cfs
    end

    def create_list_cf!(labels:, **attributes)
      items = labels.each_with_index.map do |label, sort_order|
        CustomField::Hierarchy::Item.new(label:, sort_order:)
      end
      cf = CustomField.create!(**attributes, field_format: "list",
                                             hierarchy_root: CustomField::Hierarchy::Item.new(children: items))

      CustomFields::Hierarchy::Items::RebuildPositionCacheService
        .new(user: User.system, model: cf.hierarchy_root, contract_class: EmptyContract)
        .call

      cf
    end

    # A group only names attributes; the fields also have to be on the form configuration, which
    # is what decides whether a work package offers them.
    def extend_group(type, custom_fields)
      variant = type.default_variant
      variant.custom_fields += custom_fields

      groups = variant.send(:custom_attribute_groups) || variant.default_attribute_groups
      groups << ["Custom fields", custom_fields.map(&:attribute_name)]
      variant.attribute_groups = groups
      variant.save!
    end

    def applicable?
      CustomField.where("name LIKE 'CF DEV%'").count == 0
    end
  end
end
