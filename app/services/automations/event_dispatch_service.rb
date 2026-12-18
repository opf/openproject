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

# Entry point from a work package change into the automation engine. Matches
# triggers and evaluates conditions synchronously against the just-saved state;
# action execution is deferred to Automations::RunActionsJob.
class Automations::EventDispatchService
  def initialize(work_package:, changes:, user:, comment: nil)
    @work_package = work_package
    @changes = changes
    @user = user
    @comment = comment
  end

  def call
    return unless Journal::EventConfiguration.active?
    return unless Automations::Register.any_trigger_watches?(changed_keys)

    matching_automations.each do |automation|
      matched = candidate_work_packages(automation)
                  .select { |candidate| automation.conditions_fulfilled?(candidate, user) }

      enqueue(automation, matched) if matched.any?
    end
  end

  private

  attr_reader :work_package, :changes, :user, :comment

  def changed_keys
    @changed_keys ||= changes.keys.map(&:to_sym)
  end

  def context
    @context ||= Automations::TriggerContext.new(
      work_packages: [work_package],
      changes:,
      comment:,
      actor: user,
      operation: :update
    )
  end

  def matching_automations
    waking_types = Automations::Register.triggers_watching(changed_keys).map(&:name)
    Automation.with_trigger_types(waking_types).includes(:triggers, :actions)
  end

  def candidate_work_packages(automation)
    automation.triggers
              .select { |trigger| trigger.watches.intersect?(changed_keys) }
              .flat_map { |trigger| trigger.candidate_work_packages(context) }
              .uniq
  end

  def enqueue(automation, work_packages)
    Automations::RunActionsJob.perform_later(
      automation:,
      work_packages:,
      actor: user,
      changes:,
      comment: context.comment,
      operation: context.operation
    )
  end
end
