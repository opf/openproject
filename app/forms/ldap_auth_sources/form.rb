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
  class Form < ApplicationForm
    TLS_MODES = {
      "start_tls" => "start_tls",
      "simple_tls" => "simple_tls",
      "plain_ldap" => "plain"
    }.freeze

    form do |f|
      f.fieldset_group(title: I18n.t(:label_general)) do |general|
        general.text_field(
          name: :name,
          label: attribute_label(:name),
          caption: I18n.t("ldap_auth_sources.attribute_texts.name"),
          required: true,
          disabled: seeded?,
          input_width: :medium
        )

        general.text_field(
          name: :host,
          label: attribute_label(:host),
          caption: I18n.t("ldap_auth_sources.attribute_texts.host"),
          required: true,
          disabled: seeded?,
          input_width: :medium
        )

        general.text_field(
          name: :port,
          label: attribute_label(:port),
          required: true,
          disabled: seeded?,
          input_width: :xsmall
        )
      end

      f.fieldset_group(
        title: I18n.t("ldap_auth_sources.connection_encryption"),
        description: helpers.t("ldap_auth_sources.tls_mode.section_more_info_link_html",
                               link: OpenProject::Static::Links.url_for(:ldap_encryption_documentation))
      ) do |encryption|
        encryption.radio_button_group(
          name: :tls_mode,
          label: I18n.t("ldap_auth_sources.connection_encryption"),
          visually_hide_label: true,
          disabled: seeded?
        ) do |group|
          TLS_MODES.each do |value, translation_key|
            group.radio_button(
              value:,
              label: I18n.t("ldap_auth_sources.tls_mode.#{translation_key}"),
              caption: I18n.t("ldap_auth_sources.tls_mode.#{translation_key}_description"),
              checked: model.tls_mode == value
            )
          end
        end
      end

      f.fieldset_group(title: I18n.t("ldap_auth_sources.encryption_details")) do |tls|
        tls.check_box(
          name: :verify_peer,
          label: I18n.t("ldap_auth_sources.tls_options.verify_peer"),
          caption: helpers.t("ldap_auth_sources.tls_options.verify_peer_description_html"),
          disabled: seeded?
        )

        tls.text_area(
          name: :tls_certificate_string,
          label: attribute_label(:tls_certificate_string),
          caption: I18n.t("ldap_auth_sources.tls_options.tls_certificate_description"),
          placeholder: "-----BEGIN CERTIFICATE-----\n ..... \n-----END CERTIFICATE-----",
          rows: 10,
          disabled: seeded?,
          input_width: :large
        )
      end

      f.fieldset_group(
        title: I18n.t("ldap_auth_sources.system_account"),
        description: I18n.t("ldap_auth_sources.system_account_legend")
      ) do |account|
        account.text_field(
          name: :account,
          label: attribute_label(:account),
          caption: helpers.t("ldap_auth_sources.attribute_texts.system_user_dn_html"),
          disabled: seeded?,
          input_width: :large
        )

        account.text_field(
          name: :account_password,
          type: :password,
          value: "",
          label: attribute_label(:password),
          caption: I18n.t("ldap_auth_sources.attribute_texts.system_user_password"),
          placeholder: password_placeholder,
          autocomplete: "off",
          disabled: seeded?,
          input_width: :medium
        )
      end

      f.fieldset_group(title: I18n.t("ldap_auth_sources.ldap_details")) do |details|
        details.text_field(
          name: :base_dn,
          label: attribute_label(:base_dn),
          caption: I18n.t("ldap_auth_sources.attribute_texts.base_dn"),
          disabled: seeded?,
          input_width: :large
        )

        details.text_area(
          name: :filter_string,
          label: attribute_label(:filter_string),
          caption: filter_string_caption,
          placeholder: "#{I18n.t(:label_default)}: (objectClass=*)",
          rows: 10,
          disabled: seeded?,
          input_width: :large
        )

        details.check_box(
          name: :onthefly_register,
          label: attribute_label(:onthefly),
          caption: I18n.t("ldap_auth_sources.attribute_texts.onthefly_register"),
          disabled: seeded?
        )
      end

      f.fieldset_group(
        title: I18n.t("ldap_auth_sources.user_settings"),
        description: I18n.t("ldap_auth_sources.user_settings_legend")
      ) do |mapping|
        mapping.text_field(
          name: :attr_login,
          label: attribute_label(:login),
          caption: I18n.t("ldap_auth_sources.attribute_texts.login_map"),
          placeholder: "uid",
          required: true,
          disabled: seeded?,
          input_width: :medium
        )

        { attr_firstname: [:firstname, "givenName"],
          attr_lastname: [:lastname, "sn"],
          attr_mail: [:mail, "mail"] }.each do |name, (attribute, placeholder)|
          mapping.text_field(
            name:,
            label: attribute_label(attribute),
            caption: I18n.t("ldap_auth_sources.attribute_texts.generic_map", attribute: attribute_label(attribute)),
            placeholder:,
            disabled: seeded?,
            input_width: :medium
          )
        end

        mapping.text_field(
          name: :attr_admin,
          label: attribute_label(:admin),
          caption: helpers.t("ldap_auth_sources.attribute_texts.admin_map_html"),
          disabled: seeded?,
          input_width: :medium
        )
      end

      unless seeded?
        f.submit(
          name: :submit,
          label: model.persisted? ? I18n.t(:button_save) : I18n.t(:button_create),
          scheme: :primary
        )
      end
    end

    private

    def seeded?
      model.seeded_from_env?
    end

    def attribute_label(attribute)
      LdapAuthSource.human_attribute_name(attribute)
    end

    def password_placeholder
      return if model.new_record? || model.account_password.blank?

      "●" * 15
    end

    def filter_string_caption
      helpers.safe_join(
        [
          I18n.t("ldap_auth_sources.attribute_texts.filter_string"),
          I18n.t("ldap_auth_sources.attribute_texts.filter_string_concat")
        ],
        " "
      )
    end
  end
end
