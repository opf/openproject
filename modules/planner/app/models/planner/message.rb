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
  class Message < ApplicationRecord
    self.table_name = "planner_messages"

    belongs_to :discussion
    belongs_to :user

    has_many :message_notifications, dependent: :delete_all
    has_many :notifications, through: :message_notifications

    delegate :work_package, to: :discussion
    delegate :project, to: :work_package

    acts_as_attachable view_permission: :view_work_packages,
                       add_on_new_permission: :view_work_packages,
                       add_on_persisted_permission: :view_work_packages,
                       delete_permission: :view_work_packages

    validates :text, presence: true

    def self.visible(user = User.current) = where(discussion_id: Discussion.visible(user).select(:id))

    def self.mentioned_ids(text)
      Nokogiri::HTML5.fragment(text).css("mention[data-type='user']").pluck("data-id")
    end

    def attachments_visible?(user = User.current) = discussion.visible?(user)

    def attachments_deletable?(user = User.current) = user_id == user.id && discussion.visible?(user)
  end
end
