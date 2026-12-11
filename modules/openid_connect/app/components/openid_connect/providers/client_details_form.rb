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

module OpenIDConnect
  module Providers
    class ClientDetailsForm < BaseForm
      include Redmine::I18n

      form do |f|
        %i[client_id client_secret].each do |attr|
          f.text_field(
            name: attr,
            label: I18n.t("activerecord.attributes.openid_connect/provider.#{attr}"),
            caption: I18n.t("openid_connect.instructions.#{attr}"),
            disabled: provider.seeded_from_env?,
            required: true,
            input_width: :large
          )
        end
        f.text_field(
          name: :post_logout_redirect_uri,
          label: OpenIDConnect::Provider.human_attribute_name(:post_logout_redirect_uri),
          caption: I18n.t("openid_connect.instructions.post_logout_redirect_uri"),
          disabled: provider.seeded_from_env?,
          required: false,
          input_width: :large
        )
        f.text_field(
          name: :scope,
          label: OpenIDConnect::Provider.human_attribute_name(:scope),
          caption: link_translate(
            "openid_connect.instructions.scope",
            links: {
              docs_url: "https://openid.net/specs/openid-connect-basic-1_0.html#Scopes"
            },
            external: true
          ),
          disabled: provider.seeded_from_env?,
          required: false,
          input_width: :large
        )
        f.text_area(
          name: :additional_form_action_urls,
          rows: 3,
          label: OpenIDConnect::Provider.human_attribute_name(:additional_form_action_urls),
          caption: I18n.t("authentication.instructions.additional_form_action_urls"),
          disabled: provider.seeded_from_env?,
          required: false,
          input_width: :large,
          value: provider.additional_form_action_urls.join("\n")
        )
        f.check_box(
          name: :limit_self_registration,
          label: OpenIDConnect::Provider.human_attribute_name(:limit_self_registration),
          caption: I18n.t("openid_connect.instructions.limit_self_registration"),
          disabled: provider.seeded_from_env?,
          required: true
        )
        f.check_box(
          name: :allow_remapping_of_existing_users,
          label: OpenIDConnect::Provider.human_attribute_name(:allow_remapping_of_existing_users),
          caption: I18n.t("openid_connect.instructions.allow_remapping_of_existing_users"),
          disabled: provider.seeded_from_env?,
          required: false
        )
      end
    end
  end
end
