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

module OpPrimer
  # @logical_path OpenProject/Primer
  class VirtualListComponentPreview < ViewComponent::Preview
    layout "virtual_list_preview"

    # Each request returns a page of list items. Scroll to fetch another page.
    def default(offset: nil)
      keys = Array.new(1_000) { |index| "project-update-#{index + 1}" }

      render OpPrimer::VirtualListComponent.new(id: "project-updates", label: "Project updates", keys:,
                                                fragment: offset.present?) do |list|
        keys.each.with_index(1).to_a.slice(offset.to_i, OpPrimer::VirtualListComponent::PAGE_SIZE).to_a.each do |id, number|
          list.with_item(id:) { "Project update #{number}" }
        end
      end
    end
  end
end
