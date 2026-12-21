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
    class AssigneeConflictForm < ApplicationForm
      CONTROLLER = "work-packages--categories--assignee-conflict-dialog"
      KEEP = "keep"
      ASSIGN = "assign"

      def initialize(conflict:, question:)
        super()

        @conflict = conflict
        @question = question
      end

      form do |conflict_form|
        conflict_form.radio_button_group(
          name: :choice,
          label: question,
          label_arguments: { class: "text-normal" }
        ) do |group|
          group.radio_button(
            value: KEEP,
            checked: assignee.present?,
            label: keep_label,
            caption: keep_caption
          )

          group.radio_button(
            value: ASSIGN,
            checked: assignee.blank?,
            label: I18n.t("work_packages.category_assignee_conflict.assign_to"),
            caption: I18n.t("work_packages.category_assignee_conflict.assign_to_caption", count: conflict.candidates.size),
            data: { "#{CONTROLLER}-target": "assignRadio" }
          ) do |radio|
            radio.nested_form(classes: "mt-1") do |builder|
              AssigneeSelectForm.new(builder, conflict:)
            end
          end
        end
      end

      private

      attr_reader :conflict, :question

      delegate :assignee, to: :conflict

      def keep_caption
        I18n.t("work_packages.category_assignee_conflict.keep_caption", count: conflict.candidate_category_names.size)
      end

      def keep_label
        if assignee
          I18n.t("work_packages.category_assignee_conflict.keep_assignee", name: assignee.name)
        else
          I18n.t("work_packages.category_assignee_conflict.keep_empty")
        end
      end
    end
  end
end
