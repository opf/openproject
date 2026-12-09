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

module Bim
  module IfcModels
    class IfcModelsController < BaseController
      DIRECT_UPLOAD_CALLBACK_PURPOSE = "bim_ifc_models_direct_upload_callback"

      before_action :find_project_by_project_id,
                    only: %i[index new create show defaults edit update destroy
                             validate_direct_upload_file set_direct_upload_attributes direct_upload_finished]
      before_action :find_ifc_model_object, only: %i[edit update destroy]
      before_action :find_all_ifc_models, only: %i[show defaults index]

      before_action :authorize

      menu_item :ifc_models

      def index
        @ifc_models = @ifc_models.includes(:project, :uploader)
      end

      def show
        frontend_redirect params[:id].to_i
      end

      def new
        @ifc_model = @project.ifc_models.build

        prepare_direct_upload if OpenProject::Configuration.direct_uploads?
      end

      def edit; end

      def defaults
        frontend_redirect @ifc_models.defaults.pluck(:id).uniq
      end

      def validate_direct_upload_file
        return if render_direct_upload_file_too_large

        head :no_content
      end

      def set_direct_upload_attributes
        attachment = own_unclaimed_direct_upload(params[:attachment_id])
        return head(:not_found) unless attachment
        return if render_direct_upload_file_too_large

        PendingUpload.upsert(pending_upload_attributes(attachment), unique_by: :attachment_id)

        head :no_content
      end

      def direct_upload_finished
        payload = verified_direct_upload_callback
        attachment = payload && own_unclaimed_direct_upload(payload[:attachment_id])
        return fail_direct_upload unless attachment

        service_result = nil
        # Concurrent or replayed callbacks must not create a second model for the same upload.
        attachment.with_lock do
          pending_upload = PendingUpload.find_by(attachment_id: attachment.id, project_id: @project.id)
          next if pending_upload.nil? || attachment.container_id.present?

          service_result = create_ifc_model_from_direct_upload(attachment, pending_upload)
          pending_upload.destroy! if service_result.success?
        end

        handle_direct_upload_result(service_result, attachment)
      end

      def create # rubocop:disable Metrics/AbcSize
        permitted = params.expect(bim_ifc_models_ifc_model: %w[title ifc_attachment is_default])
        service_result = ::Bim::IfcModels::CreateService
                           .new(user: current_user)
                           .call(permitted.merge(project: @project))

        @ifc_model = service_result.result

        if service_result.success?
          flash[:notice] = t("ifc_models.flash_messages.upload_successful")
          redirect_to action: :index
        else
          flash.now[:error] = service_result.message
          render action: :new, status: :unprocessable_content
        end
      end

      def update # rubocop:disable Metrics/AbcSize
        permitted = params.expect(bim_ifc_models_ifc_model: %w[title is_default])
        service_result = ::Bim::IfcModels::UpdateService
                           .new(user: current_user, model: @ifc_model)
                           .call(permitted.merge(project: @project))

        @ifc_model = service_result.result

        if service_result.success?
          flash[:notice] = t(:notice_successful_update)
          redirect_to action: :index
        else
          flash.now[:error] = service_result.message
          render action: :edit, status: :unprocessable_content
        end
      end

      def destroy
        @ifc_model.destroy!
        redirect_to action: :index, status: :see_other
      end

      private

      def render_direct_upload_file_too_large
        max_size = Setting.attachment_max_size.to_i.kilobytes
        return false if params[:fileSize].to_i <= max_size

        render json: { error: I18n.t("bim.error_direct_upload_file_too_large", size: max_size) },
               status: :unprocessable_content
        true
      end

      def prepare_direct_upload
        call = ::Attachments::PrepareUploadService
                 .bypass_allowlist(user: current_user)
                 .call(filename: "model.ifc", filesize: 0)

        call.on_failure { flash[:error] = call.message }

        @pending_upload = call.result
        @form = DirectFogUploader.direct_fog_hash(
          attachment: @pending_upload,
          success_action_redirect: direct_upload_finished_bcf_project_ifc_models_url(
            du_token: direct_upload_callback_token(@pending_upload)
          )
        )
      end

      def pending_upload_attributes(attachment)
        {
          attachment_id: attachment.id,
          project_id: @project.id,
          title: params[:title].to_s.truncate(PendingUpload::TITLE_MAX_LENGTH, omission: "").presence,
          is_default: ActiveModel::Type::Boolean.new.cast(params[:isDefault]) || false
        }
      end

      def own_unclaimed_direct_upload(attachment_id)
        return if attachment_id.blank?

        Attachment
          .pending_direct_upload
          .find_by(id: attachment_id, author_id: current_user.id, container_id: nil)
      end

      def create_ifc_model_from_direct_upload(attachment, pending_upload)
        ::Bim::IfcModels::CreateService
          .new(user: current_user)
          .call(title: pending_upload.title,
                project: @project,
                ifc_attachment: attachment,
                is_default: pending_upload.is_default)
      end

      def handle_direct_upload_result(service_result, attachment)
        return fail_direct_upload if service_result.nil?

        @ifc_model = service_result.result

        if service_result.success?
          ::Attachments::FinishDirectUploadJob.perform_later attachment.id, allowlist: false

          flash[:notice] = t("ifc_models.flash_messages.upload_successful")
          redirect_to action: :index
        else
          attachment.destroy!

          flash[:error] = service_result.message
          redirect_to action: :new
        end
      end

      def frontend_redirect(model_ids)
        props = Bim::Menus::DefaultQueryGeneratorService.new.call
        redirect_to bcf_project_frontend_path(models: JSON.dump(Array(model_ids)),
                                              query_props: props[:query_props],
                                              name: props[:name])
      end

      def find_all_ifc_models
        @ifc_models = @project.ifc_models
                              .includes(:attachments)
                              .order(created_at: :asc)
      end

      def find_ifc_model_object
        @ifc_model = @project.ifc_models.find(params.expect(:id))
      end

      def direct_upload_callback_token(attachment)
        direct_upload_callback_verifier.generate(
          {
            attachment_id: attachment.id,
            project_id: @project.id,
            user_id: current_user.id
          },
          purpose: DIRECT_UPLOAD_CALLBACK_PURPOSE,
          # The callback has to stay valid for as long as S3 accepts the signed upload form.
          expires_in: OpenProject::Configuration.fog_direct_upload_expires_in.to_i.seconds
        )
      end

      def direct_upload_callback_verifier
        Rails.application.message_verifier(DIRECT_UPLOAD_CALLBACK_PURPOSE)
      end

      def verified_direct_upload_callback
        return if params[:du_token].blank?

        payload = direct_upload_callback_verifier.verified(params[:du_token], purpose: DIRECT_UPLOAD_CALLBACK_PURPOSE)
        return unless payload.is_a?(Hash)

        payload = payload.with_indifferent_access
        payload if payload[:project_id] == @project.id && payload[:user_id] == current_user.id
      end

      def fail_direct_upload
        flash[:error] = t("bim.error_direct_upload_failed")
        redirect_to action: :new
      end
    end
  end
end
