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

class Automations::BaseService
  include Shared::BlockService

  attr_accessor :user

  def call(attributes:,
           automation:,
           &)
    set_attributes(automation, attributes)

    contract = Automations::CuContract.new(automation, user)
    result = ServiceResult.new(success: contract.validate && automation.save,
                               result: automation,
                               errors: contract.errors)

    block_with_result(result, &)
  end

  private

  def set_attributes(automation, attributes)
    actions_attributes = attributes.delete(:actions)
    conditions_attributes = attributes.delete(:conditions)
    triggers_attributes = attributes.delete(:triggers_attributes)

    automation.attributes = attributes
    set_actions(automation, actions_attributes.symbolize_keys) if actions_attributes
    set_conditions(automation, conditions_attributes.symbolize_keys) if conditions_attributes
    set_triggers(automation, triggers_attributes)
  end

  def set_actions(automation, actions_attributes)
    existing_by_key = automation.actions.index_by(&:key)
    incoming_keys = actions_attributes.keys.map(&:to_sym)

    (existing_by_key.keys - incoming_keys).each do |key|
      existing_by_key[key].mark_for_destruction
    end

    actions_attributes.each do |key, values|
      key = key.to_sym
      if (existing = existing_by_key[key])
        existing.values = values
      else
        add_action(automation, key, values)
      end
    end
  end

  def add_action(automation, key, values)
    template = automation.available_actions.detect { |a| a.key == key } ||
               Automations::Actions::Inexistent.new

    new_action = automation.actions.build(template.attributes.except("id"))
    new_action.values = values
  end

  def set_conditions(automation, conditions_attributes)
    automation.conditions = conditions_attributes.map do |key, values|
      available_condition_for(automation, key).new(values)
    end
  end

  def available_condition_for(automation, key)
    automation.available_conditions.detect { |a| a.key == key } || Automations::Conditions::Inexistent
  end

  def set_triggers(automation, attributes)
    return if attributes.blank?

    if attributes.is_a?(Hash) && attributes.keys.none? { |key| key.to_s == "id" }
      attributes = attributes.values
    end

    Array.wrap(attributes).each { |entry| assign_trigger(automation, entry.symbolize_keys) }
  end

  def assign_trigger(automation, attributes)
    type = attributes[:type].presence
    unless type.nil? || automation.available_triggers.any? { |trigger| trigger.name == type }
      automation.triggers.build[:type] = type
      return
    end

    replacement = trigger_replacement(automation, attributes)
    automation.assign_attributes(triggers_attributes: [replacement])
  end

  def trigger_replacement(automation, attributes)
    return attributes unless attributes[:id].present? && attributes[:type].present?

    existing = automation.triggers.find { |trigger| trigger.id.to_s == attributes[:id].to_s }
    return attributes unless existing && existing.type != attributes[:type]

    existing.mark_for_destruction
    attributes.except(:id)
  end
end
