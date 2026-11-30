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

module Admin
  module CustomFields
    module TypesAndVariants
      class TableComponent < OpPrimer::BorderBoxTableComponent
        columns :type_or_variant, :form
        main_column :type_or_variant
        mobile_labels :form

        def initialize(rows:, filtered: false, pagination: nil)
          super(rows:, pagination:)

          @filtered = filtered
        end

        def mobile_title = t("custom_fields.show.tabs.types_and_variants")

        def headers
          [[:type_or_variant, { caption: t("custom_fields.show.columns.type_or_variant") }],
           [:form, { caption: t("custom_fields.show.columns.form") }]]
        end

        def pagination_params = { params: { action: "types_and_variants" }, allowed_params: %w[filters] }

        def blank_icon = @filtered ? :search : :workflow

        def blank_title
          t("custom_fields.show.types_and_variants.blank_slate.#{@filtered ? 'filtered_title' : 'title'}")
        end

        def blank_description
          t("custom_fields.show.types_and_variants.blank_slate.#{@filtered ? 'filtered_description' : 'description'}")
        end
      end
    end
  end
end
