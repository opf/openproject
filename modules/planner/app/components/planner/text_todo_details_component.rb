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
  class TextTodoDetailsComponent < ApplicationComponent
    include OpPrimer::ComponentHelpers
    include OpTurbo::Streamable

    def initialize(link:, user:)
      super()
      @link = link
      @user = user
    end

    private

    attr_reader :link, :user

    delegate :task, :text_anchor, to: :link, private: true

    def owned? = link.user == user

    def recipients = Sharing.new(link).recipients

    # A to-do still named after its first message is introduced by that message.
    def show_subject? = !MessageTitle.names?(task, TextTodoMessagesComponent.messages_of(task).first)

    def toggle_form_arguments
      action = "turbo:submit-end->planner--text-todos#closeOnSuccess" unless task.closed?

      { method: :patch, data: { turbo_stream: true, action: }.compact }
    end

    def day_part = DayPartField.find.day_part_of(task)

    def day_part_options
      options_for_select(DayPartField::DAY_PARTS.map { [t("planner.day_part.#{it}"), it] }, day_part)
    end

    def delete_form_arguments
      { method: :delete, data: { turbo_stream: true, turbo_confirm: t(:text_are_you_sure) } }
    end

    def toggle_button_arguments
      {
        icon: task.closed? ? :"check-circle-fill" : :"check-circle",
        color: task.closed? ? :success : :muted,
        scheme: :invisible,
        size: :small,
        type: :submit,
        aria: { label: task.closed? ? t("planner.mark_open") : t("planner.mark_done") },
        test_selector: "planner-text-todo-toggle"
      }
    end
  end
end
