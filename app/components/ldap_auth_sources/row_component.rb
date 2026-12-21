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
  class RowComponent < OpPrimer::BorderBoxRowComponent
    alias_method :ldap_auth_source, :model

    delegate :host, to: :ldap_auth_source

    def row_css_id
      "ldap-auth-source-#{ldap_auth_source.id}"
    end

    def name
      safe_join([name_link, seeded_from_env_hint].compact, " ")
    end

    def users
      users_count
    end

    def button_links
      [action_menu]
    end

    private

    def users_count
      @users_count ||= ldap_auth_source.users.size
    end

    def name_link
      render(Primer::Beta::Link.new(href: edit_ldap_auth_source_path(ldap_auth_source), font_weight: :bold)) do
        ldap_auth_source.name
      end
    end

    def seeded_from_env_hint
      return unless ldap_auth_source.seeded_from_env?

      tooltip_id = "ldap-auth-source-seeded-#{ldap_auth_source.id}"
      text = I18n.t(:label_seeded_from_env_warning)

      safe_join(
        [
          render(Primer::Beta::Octicon.new(icon: :info, color: :muted, id: tooltip_id, "aria-label": text)),
          render(Primer::Alpha::Tooltip.new(for_id: tooltip_id, type: :description, text:, direction: :se))
        ]
      )
    end

    def action_menu
      render(Primer::Alpha::ActionMenu.new(anchor_align: :end, test_selector: "ldap-auth-source-row-menu")) do |menu|
        menu.with_show_button(icon: "kebab-horizontal", "aria-label": t(:label_more), scheme: :invisible, size: :small)

        menu.with_item(label: t(:button_test), tag: :a, href: test_connection_ldap_auth_source_path(ldap_auth_source)) do |item|
          item.with_leading_visual_icon(icon: :plug)
        end

        delete_item(menu) if users_count.zero?
      end
    end

    def delete_item(menu)
      menu.with_item(
        label: t(:button_delete),
        scheme: :danger,
        tag: :a,
        href: ldap_auth_source_path(ldap_auth_source),
        content_arguments: {
          data: {
            turbo_method: :delete,
            turbo_confirm: t(:text_are_you_sure)
          }
        }
      ) do |item|
        item.with_leading_visual_icon(icon: :trash)
      end
    end
  end
end
