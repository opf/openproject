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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Planner
  # A conversation about a passage of a work package's description or of a comment. Everybody who can see that
  # text takes part, unless it is restricted: then only its author and those mentioned in it do, and
  # administrators are no exception.
  class Discussion < ApplicationRecord
    self.table_name = "planner_discussions"

    belongs_to :work_package
    belongs_to :user

    has_one :text_anchor, inverse_of: :discussion, dependent: :delete
    has_many :messages, -> { order(:id) }, class_name: "Planner::Message", inverse_of: :discussion, dependent: :destroy
    has_many :participations, dependent: :delete_all
    has_many :participants, -> { order(:id) }, through: :participations, source: :user
    has_many :task_links, dependent: :nullify

    validates :title, :text_anchor, presence: true
    validates_associated :text_anchor

    scope :unresolved, -> { where(resolved_at: nil) }

    def self.visible(user)
      return none unless user.logged? && OpenProject::FeatureDecisions.planner_active?

      where(work_package_id: WorkPackage.visible(user).select(:id))
        .and(open_to(user))
        .where.not(id: TextAnchor.hidden_from(user).select(:discussion_id))
    end

    def self.open_to(user)
      where(restricted: false).or(where(user:)).or(where(id: Participation.where(user:).select(:discussion_id)))
    end
    private_class_method :open_to

    def visible?(user) = self.class.visible(user).exists?(id)

    def resolved? = resolved_at.present?

    def resolve(done) = update(resolved_at: (Time.current if done))

    def open_to_messages_of?(user) = restricted? || text_anchor.commentable_by?(user)

    def resolvable_by?(user) = authored_by?(user) || (!restricted? && open_to_messages_of?(user))

    def deletable_by?(user)
      authored_by?(user) || (!restricted? && user.allowed_in_project?(:edit_work_package_comments, work_package.project))
    end

    def authored_by?(user) = user_id == user.id

    def location
      { work_package_id: work_package.display_id, tab: text_anchor.in_comment? ? "activity" : "overview", planner_discussion: id }
    end
  end
end
