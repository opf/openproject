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
    # Each request returns a page of list items. Scroll to fetch another page.
    def default(offset: 0)
      count = 1_000
      start = offset.to_i.clamp(0, count - 1)
      finish = [start + OpPrimer::VirtualListComponent::PAGE_SIZE, count].min

      render OpPrimer::VirtualListComponent.new(label: "Project updates", count:, offset: start) do |list|
        (start...finish).each do |index|
          list.with_item { "Project update #{index + 1}" }
        end
      end
    end
  end
end
