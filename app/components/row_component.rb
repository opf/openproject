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

##
# Abstract view component. Subclass this for a concrete table row.
class RowComponent < ApplicationComponent
  attr_reader :table

  def initialize(row:, table:, **)
    super(row, **)
    @table = table
  end

  delegate :columns, to: :table

  def row
    model
  end

  def column_value(column)
    return custom_field_column(column) if custom_field_column?(column)

    send(column)
  end

  def custom_field_column?(column)
    column.is_a?(Queries::Selects::Shared::CustomFieldSelect)
  end

  def custom_field_column(column)
    cf = column.custom_field
    return "" unless cf

    format_custom_field_value(cf, custom_field_column_subject.formatted_custom_value_for(cf))
  end

  def column_css_class(column)
    column_css_classes[column]
  end

  def column_css_classes
    @column_css_classes ||= columns.to_h { |name| [name, name] }
  end

  def button_links
    []
  end

  def row_css_id
    nil
  end

  def row_css_class
    nil
  end

  def row_data
    {}
  end

  def scheme
    :default
  end

  def checkmark(condition, primerized: false, checked_alt_text: nil, unchecked_alt_text: nil)
    if condition
      checked_icon(primerized:, alt_text: checked_alt_text)
    elsif unchecked_alt_text
      content_tag(:span, unchecked_alt_text, class: "sr-only")
    end
  end

  private

  def checked_icon(primerized:, alt_text:)
    if primerized
      render(Primer::Beta::Octicon.new(icon: :check, **{ "aria-label": alt_text }.compact))
    elsif alt_text
      helpers.icon_wrapper("icon icon-checkmark", alt_text)
    else
      helpers.op_icon "icon icon-checkmark"
    end
  end

  def custom_field_column_subject
    model
  end

  def format_custom_field_value(_cf, custom_value)
    if custom_value.is_a?(Array)
      safe_join(Array(custom_value).compact_blank, ", ")
    else
      custom_value.to_s
    end
  end
end
