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

class Status < ApplicationRecord
  include Lists::MoveAfterAnchor

  enum :category, { to_do: "to_do", in_progress: "in_progress", closed: "closed" }

  scope :not_closed, -> { where("#{table_name}.category IS DISTINCT FROM 'closed'") }

  SORTABLE_LIST_TYPE = "status"

  default_scope { order_by_position }
  before_destroy :check_integrity
  has_many :workflow_status_transitions,
           class_name: "Workflows::StatusTransition",
           foreign_key: "old_status_id",
           inverse_of: :old_status,
           dependent: :delete_all
  has_many :defaulting_workflows,
           class_name: "Workflow",
           foreign_key: "default_status_id",
           inverse_of: :default_status,
           dependent: :restrict_with_error
  acts_as_list

  belongs_to :color, class_name: "Color"

  before_destroy :delete_workflows

  validates :name,
            presence: true,
            uniqueness: { case_sensitive: false },
            length: { maximum: 256 }

  validates :default_done_ratio, inclusion: { in: 0..100, allow_nil: false }

  validate :default_status_must_not_be_readonly
  validate :workflow_default_must_not_be_readonly

  after_save :unmark_old_default_value, if: :is_default?

  scope :visible, ->(user = User.current) { user.allowed_in_any_project?(:view_work_packages) ? all : none }

  def unmark_old_default_value
    Status.where.not(id:).update_all(is_default: false)
  end

  def workflow_default? = defaulting_workflows.exists?

  # Returns the default status for new issues
  def self.default
    find_by(is_default: true)
  end

  def self.order_by_position
    order(:position)
  end

  # Maps each given status to the number of distinct workflows that use it: in their
  # transitions, or as their default, which needs no transition to be part of them.
  def self.workflow_counts(statuses)
    ids = statuses.map(&:id)
    return {} if ids.empty?

    workflow_ids = Hash.new { |hash, key| hash[key] = Set.new }
    workflow_status_pairs(ids).each { |workflow_id, status_id| workflow_ids[status_id] << workflow_id }

    workflow_ids.slice(*ids).transform_values(&:size)
  end

  def self.default_workflow_counts(statuses)
    Workflow.where(default_status_id: statuses.map(&:id)).group(:default_status_id).count
  end

  def self.workflow_status_pairs(ids)
    transitions = Workflows::StatusTransition.touching_statuses(ids).pluck(:workflow_id, :old_status_id, :new_status_id)
    defaults = Workflow.where(default_status_id: ids).pluck(:id, :default_status_id)

    transitions.flat_map { |workflow_id, old_id, new_id| [[workflow_id, old_id], [workflow_id, new_id]] } + defaults
  end
  private_class_method :workflow_status_pairs

  def workflow_count = self.class.workflow_counts([self]).fetch(id, 0)

  def self.can_readonly?
    EnterpriseToken.allows_to?(:readonly_work_packages)
  end
  delegate :can_readonly?, to: :class

  def <=>(other)
    position <=> other.position
  end

  def to_s; name end

  def is_readonly
    return false unless can_readonly?

    super
  end
  alias :is_readonly? :is_readonly

  ##
  # Overrides cache key so that changes to EE state are reflected
  def cache_key
    "#{super}/#{can_readonly?}"
  end

  private

  def check_integrity
    count = WorkPackage.where(status_id: id).count
    return if count.zero?

    errors.add(:base, :in_use_by_work_packages, count:)
    throw :abort
  end

  def default_status_must_not_be_readonly
    if is_readonly? && is_default?
      errors.add(:is_readonly, :readonly_default_exlusive)
    end
  end

  def workflow_default_must_not_be_readonly
    errors.add(:is_readonly, :readonly_workflow_default) if is_readonly? && workflow_default?
  end

  # Deletes associated workflows
  def delete_workflows
    Workflows::StatusTransition
      .where(old_status_id: id)
      .or(Workflows::StatusTransition.where(new_status_id: id))
      .delete_all
  end
end
