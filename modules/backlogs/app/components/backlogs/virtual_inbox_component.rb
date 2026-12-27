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

module Backlogs
  class VirtualInboxComponent < ApplicationComponent
    include CommonHelper

    def initialize(project:, page:, inbox_ids: [], fragment: false, current_user: User.current)
      super()
      @project = project
      @page = page
      @inbox_ids = inbox_ids
      @fragment = fragment
      @current_user = current_user
    end

    def self.keys_for(ids)
      ids.map { |id| "work_package_#{id}" }
    end

    def call
      return empty_state if @page.empty?

      render(list) do |component|
        @page.each do |work_package|
          row = Backlogs::WorkPackageCardListItemComponent.new(
            work_package:,
            project: @project,
            container: Backlogs::Target::Inbox,
            params: backlog_filter_params,
            drag_enabled: false
          )
          component.with_item(**row.row_args) { render row }
        end
      end
    end

    private

    attr_reader :current_user

    def list
      return OpPrimer::VirtualListComponent.new(fragment: true) if @fragment

      OpPrimer::VirtualListComponent.new(
        id: "backlogs-virtual-inbox",
        label: I18n.t("backlogs.backlog_component.virtual_inbox_title", total: @page.total_entries),
        keys: self.class.keys_for(@inbox_ids),
        src: inbox_project_backlogs_backlog_path(@project, backlog_filter_params),
        heading_tag: :h4,
        data: list_data
      )
    end

    def list_data
      data = {
        controller: "sortable-lists--list",
        sortable_lists__list_type_value: Backlogs::Target::InboxId.list_type
      }
      data[:sortable_lists_selection_type] = "work_package" if batch_selection_allowed?(@project)
      data
    end

    def empty_state
      title = backlog_filters.filtered? ? "backlogs.blankslate_filtered_title" : "backlogs.inbox_component.blankslate_title"
      render(Primer::Beta::Blankslate.new) do |state|
        state.with_heading(tag: :h4).with_content(I18n.t(title))
      end
    end
  end
end
