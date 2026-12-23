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

module AI
  module SubjectSuggestions
    class Input
      def initialize(context:, form_values: {})
        @context = context
        @form_values = form_values.to_h.with_indifferent_access
      end

      def blank?
        sections.all? { |_, text| text.blank? }
      end

      def too_long?
        to_s.length > AI::TextTransformRun::MAX_INPUT_LENGTH
      end

      def to_s
        @to_s ||= begin
          filled = sections.filter_map { |label, text| "#{label}:\n#{text.strip}" if text.present? }
          ["Type: #{context.type&.name}", *filled].join("\n\n")
        end
      end

      private

      attr_reader :context, :form_values

      def sections
        @sections ||= [["Description", description], *custom_field_sections]
      end

      def description
        form? ? form_values[:description].to_s : work_package.description.to_s
      end

      def custom_field_sections
        long_text_custom_fields.map { |field| [field.name, custom_field_value(field)] }
      end

      def long_text_custom_fields
        fields_source.available_custom_fields.select(&:formattable?).sort_by { [it.position.to_i, it.id] }
      end

      def custom_field_value(field)
        return form_values.dig(:custom_fields, field.id.to_s).to_s if form?

        work_package.custom_value_for(field)&.value.to_s
      end

      def form?
        work_package.nil? || form_values.key?(:description) || form_values.key?(:custom_fields)
      end

      def fields_source
        WorkPackage.new(project: context.project, type: context.type)
      end

      def work_package
        context.work_package
      end
    end
  end
end
