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

module ITSM
  module Admin
    class HealthStatusController < ApplicationController
      include OpTurbo::ComponentStream

      layout :admin_or_frame_layout

      menu_item :helpdesk

      guard_feature_flag :helpdesk

      before_action :require_admin
      before_action :find_mail_server

      def show
        @report = @mail_server.health_reports.order(created_at: :asc).last

        respond_to do |format|
          format.html
          format.text do
            return head :not_found if @report.nil?

            timestamp = @report.created_at.iso8601
            filename = "#{@mail_server.protocol}_health_report_#{timestamp}.txt"
            send_data text_report(timestamp), filename:, type: "text/plain", disposition: :attachment
          end
        end
      end

      def create
        create_and_store_report

        redirect_to itsm_admin_mail_server_health_status_report_path(@mail_server), status: :see_other
      end

      def create_health_status_report
        create_and_store_report

        update_via_turbo_stream(component: SidePanel::HealthStatusComponent.new(@mail_server))
        respond_with_turbo_streams
      end

      private

      def admin_or_frame_layout
        return "turbo_rails/frame" if turbo_frame_request?

        "admin"
      end

      def find_mail_server
        @mail_server = MailServer.find(params.expect(:mail_server_id))
      end

      def create_and_store_report
        validator.new(@mail_server).call.save!
      end

      def validator
        case @mail_server.protocol
        when "imap"
          Adapters::Validators::ImapServerValidator
        when "smtp"
          Adapters::Validators::SmtpServerValidator
        end
      end

      def text_report(timestamp)
        {
          mail_server: @mail_server.attributes.slice("name", "protocol", "host", "port", "encryption"),
          ran_at: timestamp,
          results: @report.results.map(&:to_h).as_json
        }.to_yaml(stringify_names: true)
      end
    end
  end
end
