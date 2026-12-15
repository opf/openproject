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

class My::SearchForm < ApplicationForm
  form do |f|
    f.fieldset_group(title: helpers.t("activerecord.attributes.user_preference.header_search"), mt: 3) do |fg|
      fg.select_list(
        name: :search_mode,
        label: helpers.t("activerecord.attributes.user_preference.search_mode"),
        caption: helpers.t("activerecord.attributes.user_preference.search_mode_caption"),
        required: true,
        include_blank: false,
        input_width: :small
      ) do |select|
        %w[hybrid keyword].each do |mode|
          select.option(value: mode, label: helpers.t("activerecord.attributes.user_preference.search_modes.#{mode}"))
        end
      end

      fg.submit(name: :submit, label: helpers.t("activerecord.attributes.user_preference.button_update_search"), scheme: :default)
    end
  end
end
