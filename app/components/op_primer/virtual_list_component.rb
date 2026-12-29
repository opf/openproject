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
  class VirtualListComponent < ApplicationComponent
    PAGE_SIZE = 32
    VERSION_HEADER = "X-Turbo-Virtual-Version"

    renders_many :items, OpPrimer::BorderBoxListComponent::Item

    # Changes when rows are added, removed or reordered. A page has to report the version of the list it belongs to.
    def self.version_of(keys)
      Digest::SHA256.hexdigest(keys.join(" ")).first(16)
    end

    # @param id [String] DOM id of the list element. Required unless `fragment` is set.
    # @param keys [Array<String>] DOM ids of all rows in list order, including rows that are not rendered.
    # @param src [String] URL that answers further pages of rows. Defaults to the current URL.
    # @param fragment [Boolean] renders the rows only, as the answer to a request for a page.
    # @param list_arguments [Hash] arguments for the list element.
    def initialize(id: nil, label: nil, keys: [], src: nil, fragment: false, heading_tag: :h2, **list_arguments)
      raise ArgumentError, "id is required" if id.nil? && !fragment

      super()
      @id = id
      @label = label
      @keys = keys
      @src = src
      @fragment = fragment
      @heading_tag = heading_tag
      @list_arguments = list_arguments
    end

    private

    def list_arguments
      @list_arguments.deep_merge(
        tag: :"turbo-virtual-list",
        id: @id,
        classes: "Box Box--condensed d-block",
        role: :region,
        aria: { label: @label },
        tabindex: 0,
        src: @src || helpers.request.fullpath,
        keys: @keys.join(" "),
        version: self.class.version_of(@keys),
        "page-size": PAGE_SIZE,
        "announce-position": true,
        data: { virtual_list_target: "list" }
      )
    end

    def row_arguments(item)
      arguments = item.row_args
      arguments.merge(tag: :li, classes: class_names("Box-row", arguments[:classes]))
    end
  end
end
