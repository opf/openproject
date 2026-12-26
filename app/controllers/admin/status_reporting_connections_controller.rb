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
  class StatusReportingConnectionsController < ApplicationController
    include OpTurbo::ComponentStream

    before_action :require_admin
    before_action :find_connection, only: %i[edit update destroy check deletion_dialog]

    layout "admin"
    menu_item :status_reporting_connections

    def index
      @connections = StatusReporting::Connection.order(:name)
    end

    def new
      @connection = StatusReporting::Connection.new
    end

    def edit
      @health_report = @connection.health_reports.order(created_at: :desc).first
    end

    def create
      @connection = StatusReporting::Connection.new(connection_params)

      if @connection.save
        redirect_to edit_admin_status_reporting_connection_path(@connection), notice: t(:notice_successful_create)
      else
        render :new, status: :unprocessable_content
      end
    end

    def update
      if @connection.update(connection_params)
        redirect_to edit_admin_status_reporting_connection_path(@connection), notice: t(:notice_successful_update)
      else
        render :edit, status: :unprocessable_content
      end
    end

    def check
      StatusReporting::HealthCheck.new(connection: @connection, user: current_user).call
      redirect_to edit_admin_status_reporting_connection_path(@connection), status: :see_other
    end

    def deletion_dialog
      respond_with_dialog ::StatusReporting::DeleteConnectionDialogComponent.new(@connection)
    end

    def destroy
      @connection.destroy!
      redirect_to admin_status_reporting_connections_path, notice: t(:notice_successful_delete), status: :see_other
    end

    private

    def connection_params
      params.expect(status_reporting_connection: %i[name url client_id client_secret])
    end

    def find_connection
      @connection = StatusReporting::Connection.find(params.expect(:id))
    end
  end
end
