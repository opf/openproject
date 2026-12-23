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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module ITSM
  module Admin
    class SettingsController < ApplicationController
      include OpTurbo::ComponentStream

      layout "admin"

      menu_item :helpdesk

      guard_feature_flag :helpdesk

      before_action :require_admin

      def show
        @helpdesk_enabled = Setting.helpdesk_enabled?

        @wizard = wizard
      end

      def update # rubocop:disable Metrics/AbcSize
        p = allowed_params
        server = MailServer.find_by(protocol: p[:protocol])

        result = if server.nil?
                   MailServers::CreateService.new(user: User.current).call(p)
                 else
                   MailServers::UpdateService.new(user: User.current, model: server).call(p.except(:protocol))
                 end

        server = result.result
        if result.success?
          update_via_turbo_stream(component: SidePanelComponent.new)
          render_success_flash_message_via_turbo_stream(message: I18n.t(:notice_successful_update))
          close_server_configuration_form(protocol: server.protocol)
        else
          update_server_configuration_form(server:)
        end
      end

      def enable_helpdesk
        enabled = ActiveModel::Type::Boolean.new.cast(params[:value])
        result = enabled ? HelpdeskUsers::SetUpService.new.call : ServiceResult.success

        result
          .on_success { Setting.helpdesk_enabled = enabled }
          .on_failure { helpdesk_not_enabled(it) }

        update_settings_and_side_panel
        respond_with_turbo_streams
      end

      def edit_server_configuration
        protocol = params[:server_protocol].to_s
        server = MailServer.find_by(protocol:)

        if server.present?
          update_server_configuration_form(server:)
        else
          prefill_with_default_values(protocol:)
        end
      end

      def prefill_with_default_values(protocol:)
        set_attributes = MailServers::SetAttributesService.new(user: User.current,
                                                               model: MailServer.new,
                                                               contract_class: EmptyContract)
                                                          .call(protocol:)
        if set_attributes.success?
          update_server_configuration_form(server: set_attributes.result)
        else
          render_error_flash_message_via_turbo_stream(message: set_attributes.errors.full_messages.join(", "))
          respond_with_turbo_streams
        end
      end

      def close_server_configuration
        close_server_configuration_form(protocol: params[:server_protocol].to_s)
      end

      private

      def update_settings_and_side_panel
        update_via_turbo_stream(component: HelpdeskSettingsComponent.new(enabled: Setting.helpdesk_enabled?, wizard:))
        update_via_turbo_stream(component: SidePanelComponent.new)
      end

      def helpdesk_not_enabled(result)
        update_via_turbo_stream(component: HelpdeskToggleComponent.new)
        render_error_flash_message_via_turbo_stream(message: I18n.t("itsm.admin.helpdesk_not_enabled", reason: result.message))
      end

      def wizard
        MailServerWizard.new(model: nil)
      end

      def allowed_params
        params.expect(itsm_mail_server: %i[name host port protocol encryption])
      end

      def update_server_configuration_form(server:)
        case server.protocol
        when "imap"
          update_via_turbo_stream(component: Forms::ImapServerConfigurationFormComponent.new(server))
        when "smtp"
          update_via_turbo_stream(component: Forms::SmtpServerConfigurationFormComponent.new(server))
        end

        respond_with_turbo_streams
      end

      def close_server_configuration_form(protocol:)
        case protocol
        when "imap"
          update_via_turbo_stream(component: ImapServerConfigurationComponent.new)
        when "smtp"
          update_via_turbo_stream(component: SmtpServerConfigurationComponent.new)
        end

        respond_with_turbo_streams
      end
    end
  end
end
