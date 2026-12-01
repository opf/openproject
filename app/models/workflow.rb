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

class Workflow < ApplicationRecord
  include WorkPackageTypes::NamedReference

  belongs_to :default_status, class_name: "Status", optional: true
  has_many :type_variants, dependent: :restrict_with_error, inverse_of: :workflow
  has_many :status_transitions,
           class_name: "Workflows::StatusTransition",
           inverse_of: :workflow,
           dependent: :delete_all

  validates :name, uniqueness: { case_sensitive: false }
  validate :default_status_must_not_be_readonly

  before_validation :assign_global_default_status, on: :create

  def self.statuses(workflows, role: nil, tab: nil) # rubocop:disable Metrics/AbcSize
    transition_table, status_table = [Workflows::StatusTransition, Status].map(&:arel_table)
    ids = workflows.respond_to?(:arel) ? workflows.arel : workflows
    old_id_subselect, new_id_subselect = %i[old_status_id new_status_id].map do |foreign_key|
      subquery = transition_table.project(transition_table[foreign_key])
                                 .where(transition_table[:workflow_id].in(ids))
      subquery = subquery.where(transition_table[:role_id].eq(role.id)) if role
      subquery = apply_tab_condition(subquery, transition_table, tab) if tab
      subquery
    end
    Status.where(status_table[:id].in(old_id_subselect).or(status_table[:id].in(new_id_subselect)))
  end

  def self.apply_tab_condition(subquery, transition_table, tab)
    case tab
    when "author"
      subquery.where(transition_table[:author].eq(true))
    when "assignee"
      subquery.where(transition_table[:assignee].eq(true))
    else
      subquery.where(transition_table[:author].eq(false).and(transition_table[:assignee].eq(false)))
    end
  end

  def statuses(role: nil, tab: nil)
    return Status.none if new_record?

    self.class.statuses([id], role:, tab:)
  end

  def statuses_missing_in(other, roles:)
    statuses_used_by(roles).where.not(id: other.statuses_used_by(roles).select(:id))
  end

  def statuses_used_by(roles)
    transitions = status_transitions.where(role: roles)
    Status.where(id: transitions.select(:old_status_id)).or(Status.where(id: transitions.select(:new_status_id)))
  end

  def effective_default_status = default_status || Status.default

  def ensure_default_transition
    status = effective_default_status
    return if new_record? || status.nil?

    transition = { old_status_id: status.id, new_status_id: status.id, author: false, assignee: false }
    rows = role_ids_lacking(transition).map { |role_id| { workflow_id: id, role_id:, **transition } }
    Workflows::StatusTransition.insert_all(rows) if rows.any?
  end

  def in_use? = type_variants.exists?

  def replacement_targets = self.class.in_display_order.where.not(id:)

  private

  def role_ids_lacking(transition)
    status_transitions.where.not(role_id: status_transitions.where(transition).select(:role_id)).distinct.pluck(:role_id)
  end

  def assign_global_default_status
    self.default_status_id ||= Status.default&.id
  end

  def default_status_must_not_be_readonly
    errors.add(:default_status, :readonly) if default_status&.is_readonly?
  end
end
