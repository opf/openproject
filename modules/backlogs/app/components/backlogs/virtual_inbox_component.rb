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

    def initialize(project:, page:, fragment: false)
      super()
      @project = project
      @page = page
      @fragment = fragment
    end

    def call
      return empty_state if @page.empty?

      render(list) do |component|
        @page.each do |work_package|
          component.with_item do
            render Backlogs::WorkPackageCardComponent.new(work_package:, project: @project)
          end
        end
      end
    end

    private

    def list
      OpPrimer::VirtualListComponent.new(
        label: I18n.t("backlogs.backlog_component.virtual_inbox_title", total: @page.total_entries),
        count: @page.total_entries,
        offset: @page.offset_value,
        src: inbox_project_backlogs_backlog_path(@project, backlog_filter_params),
        heading_tag: :h4,
        fragment: @fragment
      )
    end

    def empty_state
      title = backlog_filters.filtered? ? "backlogs.blankslate_filtered_title" : "backlogs.inbox_component.blankslate_title"
      render(Primer::Beta::Blankslate.new) do |state|
        state.with_heading(tag: :h4).with_content(I18n.t(title))
      end
    end
  end
end
