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

class UserCustomFieldSections::MoveToSectionForm < ApplicationForm
  form do |move_form|
    move_form.hidden(name: :list_type, value: UserCustomFieldSection::FIELD_SORTABLE_LIST_TYPE)
    move_form.hidden(name: :prev_id, value: "")

    move_form.select_list(
      name: :list_id,
      label: UserCustomField.human_attribute_name(:custom_field_section),
      required: true,
      autofocus: true
    ) do |select|
      @sections.each do |section|
        select.option(value: section.id, label: section.name)
      end
    end
  end

  def initialize(sections:)
    super()
    @sections = sections
  end
end
