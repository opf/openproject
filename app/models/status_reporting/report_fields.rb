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

module StatusReporting
  class ReportFields
    FORMATS = { reporter: "user", revision: "int" }.freeze

    def initialize(work_package, current_user:)
      @work_package = work_package
      @current_user = current_user
      @settings = work_package.type_variant.pdf_export_templates.settings_for("status_report")
    end

    def reporter
      return @work_package.reporter if @work_package.status_report? || reporter_field_id.nil?

      value = field_value(:reporter)
      value if value.is_a?(User)
    end

    def revision
      return if @work_package.status_report?

      value = field_value(:revision)
      value if value.is_a?(Integer) && value.positive?
    end

    def reporter_field_id
      @settings[self.class.setting(:reporter)].presence&.to_i
    end

    def revision_field_id
      @settings[self.class.setting(:revision)].presence&.to_i
    end

    def self.setting(key) = :"#{key}_custom_field_id"

    def self.custom_fields_for(variant, key)
      keys = variant.attribute_groups.grep(Type::AttributeGroup).flat_map(&:members)
      field_ids = keys.filter_map do |member|
        CustomField.id_from_attribute_name(member) if CustomField.custom_field_attribute?(member)
      end

      WorkPackageCustomField.where(id: field_ids, field_format: FORMATS.fetch(key), multi_value: [false, nil]).order(:name)
    end

    private

    def field_value(key)
      field_id = @settings[self.class.setting(key)]
      field = @work_package.available_custom_fields.find do |candidate|
        candidate.id.to_s == field_id.to_s && candidate.field_format == FORMATS.fetch(key) && !candidate.multi_value?
      end

      if field&.visible?(@current_user, project: @work_package.project)
        @work_package.typed_custom_value_for(field)
      end
    end
  end
end
