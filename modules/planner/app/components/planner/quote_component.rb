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
  class QuoteComponent < ApplicationComponent
    include OpPrimer::ComponentHelpers

    def initialize(text_anchor:, task:)
      super()
      @text_anchor = text_anchor
      @task = task
    end

    private

    attr_reader :text_anchor, :task

    # The quote would repeat the name of a to-do that is still named after it.
    def link_text
      return t("planner.text_todo.show") if text_anchor.title == task.subject

      t("planner.text_todo.quote", text: text_anchor.quote)
    end

    def text_path
      anchor = "comment-#{text_anchor.journal_id}" if text_anchor.journal_id

      work_package_path(text_anchor.task_link.work_package, "activity", planner_todo: task.id, anchor:)
    end
  end
end
