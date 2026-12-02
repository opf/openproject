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

class Projects::Settings::WorkPackages::TypesController < Projects::SettingsController
  include WorkPackageTypes::TypeDeactivationErrorMessage
  include OpTurbo::ComponentStream
  include FlashMessagesOutputSafetyHelper

  menu_item :settings_work_packages

  def index
    @types = ::Type.all
    @query = params[:query].presence
    @created_by_migration = params[:created_by_migration].presence == WorkPackageTypes::MigrationFilterComponent::MIGRATED
    @migrated_variants_exist = migrated_variants.exists?
    @expanded_type_id = expanded_type_id

    render layout: false if turbo_frame_request?
  end

  def new
    respond_with_dialog Projects::Settings::WorkPackages::Types::AddDialogComponent.new(project: @project)
  end

  def create # rubocop:disable Metrics/AbcSize
    variant = ::TypeVariant.available_in(@project).find_by(id: params[:variant_id])

    return render_type_not_found if variant.nil?

    result = ::Projects::Types::AddService.new(user: current_user, model: @project).call(variant:)

    result.on_success do
      close_dialog_via_turbo_stream(Projects::Settings::WorkPackages::Types::AddDialogComponent::DIALOG_ID)
      replace_types_list
    end

    result.on_failure do
      render_error_flash_message_via_turbo_stream(message: join_flash_messages(result.errors.full_messages))
    end

    respond_to_with_turbo_streams(status: result)
  end

  def destroy # rubocop:disable Metrics/AbcSize
    type = ::Type.find_by(id: params[:id])

    return render_type_not_found if type.nil? || !@project.project_types.exists?(type_id: type.id)

    variant = @project.type_variant(type)

    result = ::Projects::Types::RemoveService.new(user: current_user, model: @project).call(variant:)

    result.on_success { replace_types_list }

    result.on_failure do
      render_error_flash_message_via_turbo_stream(
        message: join_flash_messages(
          type_deactivation_error_messages(variant, project_ids: [@project.id])
        )
      )
    end

    respond_to_with_turbo_streams(status: result)
  end

  private

  def migrated_variants
    ::TypeVariant
      .non_default_variants
      .created_by_migration
      .available_in(@project)
      .where(type_id: @project.project_types.select(:type_id))
  end

  # Reload so the repainted list no longer sees the association's cached types.
  def replace_types_list
    replace_via_turbo_stream(
      component: Projects::Settings::WorkPackages::Types::ListComponent.new(
        project: @project.reload, expanded_type_id:
      )
    )
  end

  def expanded_type_id
    params[:expand].to_i
  end

  def render_type_not_found
    render_error_flash_message_via_turbo_stream(message: t("projects.settings.types.type_not_found"))

    respond_to_with_turbo_streams(status: :unprocessable_content)
  end
end
