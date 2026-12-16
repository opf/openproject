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

module WorkPackages
  module CommentAudiences
    class Regular < CommentAudience
      def key = Journal::REGULAR_AUDIENCE

      def label = I18n.t("activities.work_packages.activity_tab.regular_comment")

      def description = I18n.t("activities.work_packages.activity_tab.regular_comment_description")

      def icon = :comment

      def confirmation
        Confirmation.new(
          title: I18n.t("activities.work_packages.activity_tab.internal_comment_confirmation.title"),
          description: I18n.t("activities.work_packages.activity_tab.internal_comment_confirmation.description"),
          button_text: I18n.t("activities.work_packages.activity_tab.internal_comment_confirmation.confirm_button_text")
        )
      end

      def available?(**) = true
    end
  end
end
