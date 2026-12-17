# frozen_string_literal: true

#-- copyright
# OpenProject is an open source project management software.
# Copyright (C) the OpenProject GmbH
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License version 3.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module StatusReporting
  class ReportAttributeGroups
    LEGACY_SETTINGS = %i[reporter_custom_field_id revision_custom_field_id].freeze

    def initialize(variant)
      @variant = variant
    end

    def call(groups)
      legacy_fields = legacy_field_keys
      groups = groups.filter_map { |group| without_legacy_fields(group, legacy_fields) }
      attribute_groups = groups.grep(Type::AttributeGroup)
      return groups if attribute_groups.any? { |group| group.attributes.include?("reporter") }

      with_reporter(groups, attribute_groups.find { |group| group.key == :people })
    end

    private

    attr_reader :variant

    def legacy_field_keys
      variant.pdf_export_templates.settings_for("status_report").values_at(*LEGACY_SETTINGS).compact_blank.map do |id|
        "custom_field_#{id}"
      end
    end

    def without_legacy_fields(group, fields)
      return group unless group.is_a?(Type::AttributeGroup)

      attributes = group.attributes - fields
      return group if attributes == group.attributes

      group.dup.tap { |copy| copy.attributes = attributes } if attributes.any?
    end

    def with_reporter(groups, people)
      return groups + [Type::AttributeGroup.new(variant, :people, ["reporter"])] unless people

      reporter_group = people.dup.tap { |group| group.attributes = people.attributes + ["reporter"] }
      groups.map { |group| group.equal?(people) ? reporter_group : group }
    end
  end
end
