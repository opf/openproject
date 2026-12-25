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
  class MySpaceMenuComponent < ApplicationComponent
    ICONS = {
      work_packages: "check-circle",
      boards: "op-boards",
      meetings: "comment-discussion",
      documents: "note",
      wiki: "book"
    }.freeze

    def call
      render(Primer::Alpha::ActionList.new(classes: "op-app-menu--items", id: "planner-my-space-menu")) do |list|
        list.with_heading(title: t("planner.project_name"), align_items: :flex_start)

        SpacesController::MODULES.each do |name|
          list.with_item(href: planner_space_path(name), label: t("planner.space.#{name}")) do |item|
            item.with_leading_visual_icon(icon: ICONS.fetch(name.to_sym))
          end
        end
      end
    end
  end
end
