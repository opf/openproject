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

module StatusReporting
  class ConnectionForm < ApplicationForm
    form do |connection_form|
      connection_form.text_field(
        name: :name,
        label: t("status_reporting.connections.name"),
        required: true,
        input_width: :large
      )

      connection_form.text_field(
        name: :url,
        label: t("status_reporting.connections.url"),
        type: :url,
        required: true,
        input_width: :large
      )

      connection_form.text_field(
        name: :client_id,
        label: t("activerecord.attributes.oauth_client.client_id"),
        required: true,
        input_width: :large
      )

      connection_form.text_field(
        name: :client_secret,
        label: t("activerecord.attributes.oauth_client.client_secret"),
        type: :password,
        value: "",
        autocomplete: "new-password",
        required: model.new_record?,
        input_width: :large
      )

      connection_form.submit(name: :submit, label: model.persisted? ? t(:button_save) : t(:button_create), scheme: :primary)
    end

    def t(...)
      I18n.t(...)
    end
  end
end
