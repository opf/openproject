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

module ::Webhooks
  module Outgoing
    module Webhooks
      class TableComponent < OpPrimer::BorderBoxTableComponent
        columns :name, :enabled, :selected_projects, :events
        main_column :name
        mobile_columns :name, :enabled, :selected_projects
        mobile_labels :enabled, :selected_projects

        def has_actions? = true

        def row_class
          RowComponent
        end

        def headers
          [
            [:name, { caption: I18n.t("attributes.name") }],
            [:enabled, { caption: I18n.t(:label_active) }],
            [:selected_projects, { caption: ::Webhooks::Webhook.human_attribute_name(:projects) }],
            [:events, { caption: ::Webhooks::Webhook.human_attribute_name(:events) }]
          ]
        end

        def mobile_title
          I18n.t("webhooks.plural")
        end

        def blank_title
          I18n.t("webhooks.outgoing.no_results_table")
        end

        def blank_icon
          :webhook
        end
      end
    end
  end
end
