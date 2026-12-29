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

module Members
  module MembershipLinks
    def shared_work_packages? = member.shared_work_package_ids.present?

    def shared_work_packages_count = member.shared_work_package_ids.length

    delegate :all_shared_work_packages_count, to: :member

    def shared_work_packages_link
      link_to I18n.t(:label_x_work_packages, count: shared_work_packages_count),
              shared_work_packages_url,
              target: "_blank",
              rel: "noopener"
    end

    def shared_work_packages_url
      if member.other_shared_work_packages_count.zero?
        all_shared_work_packages_url
      else
        helpers.project_work_packages_with_ids_path(member.shared_work_package_ids, member.project)
      end
    end

    def all_shared_work_packages_link
      link_to I18n.t(:label_x_work_packages, count: all_shared_work_packages_count),
              all_shared_work_packages_url,
              target: "_blank",
              rel: "noopener"
    end

    def all_shared_work_packages_url
      helpers.project_work_packages_shared_with_path(member.principal, member.project)
    end

    def administration_settings_link
      link_to "administration settings",
              edit_user_path(member.principal, tab: :groups),
              target: "_blank",
              rel: "noopener"
    end
  end
end
