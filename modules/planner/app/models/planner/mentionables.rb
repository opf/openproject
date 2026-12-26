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
  # Those who can be mentioned about a text, which are the ones who can see it anyway. In a restricted
  # discussion, mentioning them gives them access, which only its author can do.
  module Mentionables
    def self.shareable? = EnterpriseToken.allows_to?(:work_package_sharing)

    def self.for_new(work_package:, user:, journal: nil, restricted: false)
      return User.none if restricted && !shareable?

      permission = journal&.internal? ? :view_internal_comments : :view_work_packages

      User
        .visible(user)
        .active
        .where(id: User.allowed_members_on_work_package(:view_work_packages, work_package).select(:id))
        .where(id: User.allowed_members_on_work_package(permission, work_package).select(:id))
        .where.not(id: user.id)
    end

    def self.for_existing(discussion, user:)
      everybody = for_new(work_package: discussion.work_package, journal: discussion.text_anchor.journal, user:,
                          restricted: discussion.restricted?)
      return everybody unless discussion.restricted?

      others = User.where(id: [discussion.user_id, *discussion.participant_ids]).where.not(id: user.id)
      discussion.authored_by?(user) ? others.or(User.where(id: everybody.select(:id))) : others
    end
  end
end
