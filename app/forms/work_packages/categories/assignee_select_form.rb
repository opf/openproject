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
    class AssigneeSelectForm < ApplicationForm
      CONTROLLER = AssigneeConflictForm::CONTROLLER

      def initialize(conflict:)
        super()

        @conflict = conflict
      end

      form do |select_form|
        select_form.select_list(
          name: :assignee_id,
          label: I18n.t("work_packages.category_assignee_conflict.assignee_select_label"),
          visually_hide_label: true,
          data: { "#{CONTROLLER}-target": "assigneeSelect", action: "change->#{CONTROLLER}#selectAssign" }
        ) do |list|
          conflict.candidates.each do |candidate|
            list.option(
              label: option_label(candidate),
              value: candidate.assignee.id,
              data: { assignee_name: candidate.assignee.name }
            )
          end
        end
      end

      private

      attr_reader :conflict

      def option_label(candidate)
        I18n.t("work_packages.category_assignee_conflict.candidate_option",
               name: candidate.assignee.name,
               categories: candidate.category_names.to_sentence)
      end
    end
  end
end
