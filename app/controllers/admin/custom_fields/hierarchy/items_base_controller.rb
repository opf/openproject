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
  module CustomFields
    module Hierarchy
      class ItemsBaseController < ApplicationController
        include OpTurbo::ComponentStream
        include TreeViewFormValues
        include SortableLists::DropRequestValidation

        configure_drop_request list_type: CustomField::Hierarchy::Item::SORTABLE_LIST_TYPE, list_id_scoped: true

        layout :admin_or_frame_layout

        before_action :require_admin
        before_action :find_custom_field
        before_action :find_active_item, except: %i[edit update drop change_parent destroy]
        before_action :find_non_root_item, only: %i[edit update drop change_parent destroy]

        # See https://github.com/hotwired/turbo-rails?tab=readme-ov-file#a-note-on-custom-layouts
        def admin_or_frame_layout
          return "turbo_rails/frame" if turbo_frame_request?

          "admin"
        end

        def index; end

        def show
          render action: :index
        end

        def new
          @new_item = @active_item.children.build(sort_order: params[:position])
        end

        def edit; end

        def create
          call = ::CustomFields::Hierarchy::Items::CreateService
            .new(user: current_user)
            .call(create_item_params.merge(parent: @active_item))

          if call.success?
            redirect_to action: :new, position: call.result.sort_order + 1
          else
            @new_item = call.result
            render :new
          end
        end

        def update
          call = ::CustomFields::Hierarchy::Items::UpdateService
            .new(user: current_user, model: @active_item)
            .call(update_item_params)

          if call.success?
            redirect_to action: :show, id: @active_item.parent, status: :see_other
          else
            update_via_turbo_stream(
              component: ItemComponent.new(item: @active_item, custom_field: @custom_field, show_edit_form: true)
            )
            respond_with_turbo_streams
          end
        end

        def drop
          sort_order = requested_sort_order
          return render_move_error(I18n.t(:error_invalid_list_move_anchor)) if sort_order.nil?

          call = ::CustomFields::Hierarchy::Items::UpdateService
            .new(user: current_user, model: @active_item)
            .call(sort_order:)

          if call.success?
            render_moved_items
          else
            render_move_error(call.errors.full_messages.to_sentence)
          end
        end

        def change_parent
          new_parent = find_new_parent
          if new_parent.nil?
            render_error_flash_message_via_turbo_stream(message: I18n.t(:notice_parent_item_not_found))
            return respond_with_turbo_streams(&:html)
          end

          call = ::CustomFields::Hierarchy::Items::UpdateService
            .new(user: current_user, model: @active_item)
            .call(parent: new_parent)

          if call.success?
            redirect_to action: :show, id: new_parent, status: :see_other, notice: I18n.t(:notice_successful_update)
          else
            render_error_flash_message_via_turbo_stream(message: call.errors.full_messages.to_sentence)
            respond_with_turbo_streams(&:html)
          end
        end

        def destroy
          call = ::CustomFields::Hierarchy::Items::DeleteService
            .new(user: current_user, model: @active_item)
            .call

          if call.success?
            update_via_turbo_stream(component: ItemsComponent.new(item: @active_item.parent.reload))
          else
            render_error_flash_message_via_turbo_stream(message: call.errors.full_messages.to_sentence)
          end

          respond_with_turbo_streams(&:html)
        end

        def deletion_dialog
          respond_with_dialog DeleteItemDialogComponent.new(custom_field: @custom_field, hierarchy_item: @active_item)
        end

        def change_parent_dialog
          respond_with_dialog ChangeItemParentDialogComponent.new(
            custom_field: @custom_field,
            hierarchy_item: @active_item
          )
        end

        def item_actions
          render Item::ActionsComponent.new(@active_item), layout: false
        end

        private

        def requested_sort_order
          return unless valid_drop_request? && drop_params[:list_id] == @active_item.parent_id.to_s
          return 0 if drop_params[:prev_id] == ""

          anchor_id = Lists::MoveAfterAnchor.canonical_id(drop_params[:prev_id])
          anchor = @active_item.siblings.find_by(id: anchor_id) if anchor_id
          anchor.sort_order + 1 if anchor
        end

        def render_moved_items
          update_via_turbo_stream(component: ItemsComponent.new(item: @active_item.parent.reload), method: :morph)
          respond_with_turbo_streams
        end

        def render_move_error(message)
          render_error_flash_message_via_turbo_stream(message:)
          respond_with_turbo_streams(status: :unprocessable_content)
        end

        def create_item_params
          params.expect(custom_field_hierarchy_item: %i[label short weight sort_order])
        end

        def update_item_params
          params.expect(custom_field_hierarchy_item: %i[label short weight])
        end

        def find_new_parent
          @custom_field.hierarchy_root.self_and_descendants.find_by(id: selected_tree_view_value(params[:new_parent_id]))
        end

        def find_custom_field
          raise SubclassResponsibilityError
        end

        def find_active_item
          @active_item = if params[:id].present?
                           @custom_field.hierarchy_root.self_and_descendants.including_children.find(params.expect(:id))
                         else
                           @custom_field.hierarchy_root
                         end
        end

        def find_non_root_item
          @active_item = @custom_field.hierarchy_root.descendants.including_children.find(params.expect(:id))
        end
      end
    end
  end
end
