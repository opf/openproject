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
    class RequestFormsController < ApplicationController
      layout "admin"

      guard_feature_flag :service_portal
      menu_item :admin_service_portal

      before_action :require_admin
      before_action :find_form, only: %i[edit update destroy]
      before_action :load_options, except: :destroy

      def new
        @request_form = RequestForm.new(ask_for_location: true)
        render :edit
      end

      def edit
        render
      end

      def create
        @request_form = RequestForm.new(form_attributes)
        save
      end

      def update
        @request_form.assign_attributes(form_attributes)
        save
      end

      def destroy
        @request_form.destroy!
        redirect_to itsm_admin_service_portal_path, notice: t(:notice_successful_delete), status: :see_other
      end

      private

      def find_form
        @request_form = RequestForm.find(params.expect(:id))
      end

      def load_options
        @projects = Project.active.order(:name)
        @types = Type.order(:name)
      end

      def form_attributes
        params.expect(request_form: %i[name summary category project_id type_id ask_for_location allow_attachments])
      end

      def save
        if @request_form.save
          redirect_to itsm_admin_service_portal_path, notice: t(:notice_successful_update), status: :see_other
        else
          render :edit, status: :unprocessable_content
        end
      end
    end
  end
end
