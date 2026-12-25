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
  # The people taking part in a to-do. Its owner shares it by mentioning them in a message, which gives them
  # access to that to-do only, and to none of the owner's other ones.
  class Sharing
    def self.available? = EnterpriseToken.allows_to?(:work_package_sharing)

    def initialize(link)
      @link = link
    end

    def recipients
      @recipients ||= User.where(id: shares.select(:user_id)).order(:id).to_a
    end

    def participants = [link.user, *recipients]

    def shares = Member.where(entity: link.task)

    # Sharing a to-do quotes the work package, so it is limited to those who can see that anyway.
    def self.candidates(work_package:, user:)
      return User.none unless available?

      User
        .visible(user)
        .active
        .where(id: User.allowed_members_on_work_package(:view_work_packages, work_package).select(:id))
        .where.not(id: user.id)
    end

    def mentionable_by(user)
      others = User.where(id: participants.map(&:id)).where.not(id: user.id)
      return others unless user == link.user

      others.or(User.where(id: self.class.candidates(work_package: link.work_package, user:).select(:id)))
    end

    private

    attr_reader :link
  end
end
