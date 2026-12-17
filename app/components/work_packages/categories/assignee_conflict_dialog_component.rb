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
  module Categories
    class AssigneeConflictDialogComponent < ApplicationComponent
      include OpPrimer::ComponentHelpers
      include OpTurbo::Streamable

      DIALOG_ID = "category-assignee-conflict-dialog"
      FORM_ID = "category-assignee-conflict-form"

      def initialize(conflict:, assignee: nil)
        super()

        @conflict = conflict
        @assignee = assignee
      end

      private

      attr_reader :conflict, :assignee

      def dialog_arguments
        {
          id: DIALOG_ID,
          title: I18n.t("work_packages.category_assignee_conflict.title"),
          size: :medium_portrait,
          data: { controller: AssigneeConflictForm::CONTROLLER }
        }
      end

      def form_class = AssigneeConflictForm

      def form_arguments
        {
          id: FORM_ID,
          url: "#",
          method: :get,
          data: { action: "submit->#{AssigneeConflictForm::CONTROLLER}#apply" }
        }
      end

      def question
        if conflict.suggestions.one?
          I18n.t("work_packages.category_assignee_conflict.different_default_assignee",
                 category: conflict.suggestions.first.category.name)
        else
          I18n.t("work_packages.category_assignee_conflict.different_default_assignees")
        end
      end
    end
  end
end
