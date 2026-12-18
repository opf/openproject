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

class Automation < ApplicationRecord
  validates :name, length: { maximum: 255, minimum: 1 }
  validate :must_have_at_least_one_trigger
  validate :must_not_have_more_than_one_button_trigger

  # This code was moved from custom actions and it's decisions unchanged
  # rubocop:disable Rails/HasAndBelongsToMany
  has_and_belongs_to_many :status_conditions, class_name: "Status", join_table: :automations_statuses
  has_and_belongs_to_many :role_conditions, class_name: "Role", join_table: :automations_roles
  has_and_belongs_to_many :type_conditions, class_name: "Type", join_table: :automations_types
  has_and_belongs_to_many :project_conditions, class_name: "Project", join_table: :automations_projects
  # rubocop:enable Rails/HasAndBelongsToMany

  has_many :triggers,
           -> { order(:id) },
           class_name: "Automations::Triggers::Base",
           dependent: :destroy,
           inverse_of: :automation
  accepts_nested_attributes_for :triggers

  has_many :actions,
           -> { order(:position, :id) },
           class_name: "Automations::Actions::Base",
           dependent: :destroy,
           inverse_of: :automation
  accepts_nested_attributes_for :actions, allow_destroy: true

  after_save :persist_conditions

  attribute :conditions
  define_attribute_method "conditions"

  acts_as_list

  scope :with_trigger, ->(trigger) {
    joins(:triggers).where(automation_triggers: { type: trigger.sti_name }).distinct
  }

  scope :with_button_trigger, -> { with_trigger(Automations::Triggers::Button) }

  def button_trigger
    triggers.find { |trigger| trigger.is_a?(Automations::Triggers::Button) }
  end

  def status_report_receive_trigger?
    triggers.reject(&:marked_for_destruction?).any? do |trigger|
      trigger.is_a?(Automations::Triggers::StatusReportReceived) || trigger.is_a?(Automations::Triggers::StatusReportUpdated)
    end
  end

  def sends_status_report?
    actions.grep(Automations::Actions::SendStatusReport).any? { |action| !action.marked_for_destruction? }
  end

  def reload(*args)
    @conditions = nil
    super
  end

  def self.order_by_name
    order(:name)
  end

  def self.order_by_position
    order(:position)
  end

  def available_triggers
    ::Automations::Register.triggers
  end

  def all_actions
    all_of(available_actions, actions)
  end

  def available_actions
    ::Automations::Register.actions.flat_map(&:templates)
  end

  def all_conditions
    all_of(available_conditions, conditions)
  end

  delegate :available_conditions, to: :class

  def conditions
    @conditions ||= available_conditions.filter_map do |condition_class|
      condition_class.getter(self)
    end
  end

  def conditions=(new_conditions)
    conditions_will_change!
    @conditions = new_conditions
  end

  def conditions_fulfilled?(work_package, user)
    conditions.all? { |c| c.fulfilled_by?(work_package, user) } && actions_available?(work_package, user)
  end

  def actions_available?(work_package, user)
    actions.grep(Automations::Actions::SendStatusReport).all? { |step| step.available_for?(work_package:, user:) }
  end

  def self.available_conditions
    ::Automations::Register.conditions
  end

  private

  def all_of(availables, actual)
    availables.map do |available|
      existing = actual.detect { |a| a.key == available.key }

      existing || (available.is_a?(Class) ? available.new : available)
    end
  end

  def persist_conditions
    available_conditions.map do |condition_class|
      condition = conditions.detect { |c| c.instance_of?(condition_class) }

      condition_class.setter(self, condition)
    end
  end

  def must_have_at_least_one_trigger
    errors.add(:triggers, :blank) if triggers.reject(&:marked_for_destruction?).empty?
  end

  def must_not_have_more_than_one_button_trigger
    button_count = triggers
                     .reject(&:marked_for_destruction?)
                     .count { |trigger| trigger.is_a?(Automations::Triggers::Button) }
    errors.add(:triggers, :invalid) if button_count > 1
  end
end
