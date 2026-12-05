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
  class ServicePortalController < ApplicationController
    guard_feature_flag :service_portal
    menu_item :service_portal

    before_action :require_login, except: :show
    before_action :load_request_form, only: %i[new review create]
    no_authorization_required! :show
    authorization_checked! :new, :review, :create, :receipt

    def show
      available_forms = RequestForm.available.select { |form| form.available_to?(current_user) }
      @categories = available_forms.map(&:category).compact_blank.uniq.sort
      @category = params[:category].presence_in(@categories)
      category_forms = @category ? available_forms.select { |form| form.category == @category } : available_forms
      @filter = RequestCatalogFilter.new(params.permit(catalog: %i[q project_id type_id sort]).fetch(:catalog, {}))
      @projects = category_forms.map(&:project).uniq.sort_by(&:name)
      @types = category_forms.map(&:type).uniq.sort_by(&:name)
      @forms = @filter.apply(category_forms)
    end

    def new
      @submission = ServiceRequest.new
      render :request_form
    end

    def review
      @submission = ServiceRequest.new(submission_attributes)
      return render :request_form, status: :unprocessable_entity unless @submission.valid?

      render :review
    end

    def create
      @submission = ServiceRequest.new(submission_attributes)
      return render :request_form if params[:back].present?

      result = SubmitServiceRequestService.new(user: current_user, request_form: @request_form)
                                          .call(@submission, uploads:)
      if result.success?
        redirect_to itsm_service_request_receipt_path(result.result.receipt_token),
                    notice: t("itsm.service_portal.request_created"), status: :see_other
      else
        if result.result.is_a?(Attachment)
          @submission.errors.merge!(result.errors)
          render :review, status: :unprocessable_entity
        else
          @submission.errors.merge!(result.errors) if result.result != @submission
          render :request_form, status: :unprocessable_entity
        end
      end
    end

    def receipt
      @receipt = PortalRequest.find_signed(params[:token], purpose: PortalRequest::RECEIPT_PURPOSE)
      render_404 unless @receipt&.work_package&.author_id == current_user.id
    end

    private

    def load_request_form
      @request_form = RequestForm.available.find(params[:id])
      render_404 unless @request_form.available_to?(current_user)
    end

    def submission_attributes
      attributes = params.expect(service_request: %i[subject description location])
      attributes.delete(:description) unless @request_form.collects?("description")
      attributes.delete(:location) unless @request_form.collects?("location")
      attributes
    end

    def uploads
      Array(params.dig(:service_request, :attachments)).grep(ActionDispatch::Http::UploadedFile)
    end
  end
end
