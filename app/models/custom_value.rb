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

class CustomValue < ApplicationRecord
  belongs_to :custom_field
  belongs_to :customized, polymorphic: true

  scope :for_semantic_key, ->(semantic_key) { joins(:custom_field).where(custom_fields: { semantic_key: }) }

  validate :validate_presence_of_required_value
  validate :validate_format_of_value
  validate :validate_type_of_value
  validate :validate_length_of_value
  validate :validate_range_of_value

  after_create :activate_custom_field_in_customized_project, if: -> { customized.is_a?(Project) }

  delegate :typed_value,
           to: :strategy

  delegate :editable?,
           :admin_only?,
           :required?,
           :is_for_all?,
           :max_length,
           :min_length,
           :max_bound,
           :min_bound,
           :numeric_bounds_possible?,
           :length_limits_possible?,
           :calculated_value?,
           to: :custom_field

  delegate :to_s, to: :value

  def value=(val)
    parsed_value = strategy.parse_value(val)

    super(parsed_value)
  end

  def strategy
    @strategy ||= begin
      format = custom_field&.field_format || "empty"
      OpenProject::CustomFieldFormat.find_by(name: format).formatter.new(self)
    end
  end

  def default?
    value_is_included_in_multi_value_default? \
      || value_is_same_as_default?
  end

  def formatted_value
    return I18n.t(:label_custom_value_no_longer_available) unless available_in_project?

    strategy.formatted_value
  end

  def available_in_project?
    return true if custom_field.nil? || !custom_field.project_specific_values_supported?
    return true if customized.nil? || value.blank?

    custom_field.usable_value_id?(customized.project, value)
  end

  def activate_custom_field_in_customized_project
    return if default? || value.blank?

    # if a custom value is created for a project via CustomValue.create(...),
    # the custom field needs to be activated in the project
    unless customized&.project_custom_fields&.include?(custom_field)
      customized.project_custom_fields << custom_field
    end
  end

  protected

  def value_is_included_in_multi_value_default?
    return false unless custom_field.multi_value?

    [custom_field.default_value, value].all?(&:blank?) \
      || custom_field.default_value&.include?(value_comparable_with_default)
  end

  def value_is_same_as_default?
    value_comparable_with_default == custom_field.default_value
  end

  def value_comparable_with_default
    custom_field.list? ? value.presence : custom_field.cast_value(value)
  end

  def validate_presence_of_required_value
    errors.add(:value, :blank) if value_required? && !strategy.value_present?
  end

  ##
  # Custom fields can be required for two reasons:
  # 1. They are globally required by an admin in the custom field itself
  # 2. The customized object allows defining required state somewhere else
  #    (e.g., work packages use required attributes in the type/variant form configuration)
  def value_required?
    if customized
      customized.custom_field_required?(custom_field)
    else
      custom_field.required?
    end
  end

  def validate_format_of_value
    if value.present? && custom_field.has_regexp? && !(value =~ Regexp.new(custom_field.regexp))
      errors.add(:value, :regex_match_failed, expression: custom_field.regexp)
    end
  rescue RegexpError => e
    errors.add(:base, :regex_invalid)
    Rails.logger.error "Custom Field ID#{custom_field_id} has an invalid regex: #{e.message}"
  end

  def validate_type_of_value
    if value.present?
      validation_error = strategy.validate_type_of_value
      if validation_error
        errors.add(:value, validation_error)
      end
    end
  end

  def validate_length_of_value
    return unless length_limits_possible?

    if value.present? && (min_length.present? || max_length.present?)
      validate_min_length_of_value
      validate_max_length_of_value
    end
  end

  def validate_range_of_value
    return unless numeric_bounds_possible?
    return if value.blank? || errors.include?(:value)

    validate_min_bound_of_value
    validate_max_bound_of_value
  end

  private

  def validate_min_length_of_value
    errors.add(:value, :too_short, count: min_length) if min_length > 0 && value.length < min_length
  end

  def validate_max_length_of_value
    errors.add(:value, :too_long, count: max_length) if max_length > 0 && value.length > max_length
  end

  def validate_min_bound_of_value
    errors.add(:value, :greater_than_or_equal_to, count: min_bound) if min_bound && typed_value < min_bound
  end

  def validate_max_bound_of_value
    errors.add(:value, :less_than_or_equal_to, count: max_bound) if max_bound && typed_value > max_bound
  end
end
