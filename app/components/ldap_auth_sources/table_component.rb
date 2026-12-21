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

module LdapAuthSources
  class TableComponent < OpPrimer::BorderBoxTableComponent
    columns :name, :host, :users
    main_column :name
    mobile_labels :host, :users

    def has_actions? = true

    def headers
      [
        [:name, { caption: LdapAuthSource.human_attribute_name(:name) }],
        [:host, { caption: LdapAuthSource.human_attribute_name(:host) }],
        [:users, { caption: I18n.t(:label_user_plural) }]
      ]
    end

    def mobile_title
      I18n.t(:label_ldap_auth_source_plural)
    end

    def blank_icon
      :server
    end
  end
end
