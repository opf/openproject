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

module MeetingAgendaItems
  module SortableItem
    private

    def sortable_item?
      return false if @presentation_mode || @meeting_agenda_item.vote_based_ordering?

      @meeting_agenda_item.agenda_editable?
    end

    def sortable_item_data(mobility: nil)
      return {} unless sortable_item?

      {
        controller: "sortable-lists--item",
        sortable_lists__item_id_value: @meeting_agenda_item.id,
        sortable_lists__item_type_value: MeetingAgendaItem::SORTABLE_LIST_TYPE,
        sortable_lists__item_label_value: @meeting_agenda_item.display_title,
        sortable_lists__item_mobility_value: mobility
      }.compact
    end
  end
end
