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
  # Mounted once per page. Work packages are loaded and exchanged in the browser, so the controller looks
  # for their texts itself.
  class TextTodosComponent < ApplicationComponent
    def call
      tag.div(data: {
                controller: "planner--text-todos",
                planner__text_todos_list_url_value: planner_text_todos_path,
                planner__text_todos_dialog_url_value: new_dialog_planner_tasks_path,
                planner__text_todos_max_length_value: TextAnchor::MAX_QUOTE_LENGTH,
                planner__text_todos_context_length_value: TextAnchor::CONTEXT_LENGTH
              })
    end
  end
end
