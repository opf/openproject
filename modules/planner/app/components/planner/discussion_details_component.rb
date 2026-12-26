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

module Planner
  class DiscussionDetailsComponent < ApplicationComponent
    include OpPrimer::ComponentHelpers
    include OpTurbo::Streamable

    def initialize(discussion:, user:)
      super()

      @discussion = discussion
      @user = user
    end

    private

    attr_reader :discussion, :user

    delegate :text_anchor, :resolved?, to: :discussion, private: true

    def owned? = discussion.authored_by?(user)

    def participants = owned? ? discussion.participants : []

    def deletable? = discussion.deletable_by?(user)

    def pinned?
      return @pinned if defined?(@pinned)

      @pinned = TaskLink.exists?(user:, discussion:, task_id: WorkPackage.with_status_open.select(:id))
    end

    def pin_form_arguments
      confirmation = t("planner.discussion.unpin_confirmation") if pinned?

      { url: pin_planner_discussion_path(discussion), method: pinned? ? :delete : :post,
        data: { turbo_stream: true, turbo_confirm: confirmation }.compact }
    end

    def resolve_form_arguments
      action = "turbo:submit-end->planner--discussions#closeOnSuccess" unless resolved?

      { url: resolve_planner_discussion_path(discussion), method: :patch, data: { turbo_stream: true, action: }.compact }
    end

    def delete_form_arguments
      { method: :delete, data: { turbo_stream: true, turbo_confirm: t(:text_are_you_sure) } }
    end

    def pin_button_arguments
      label = pinned? ? t("planner.discussion.unpin") : t("planner.discussion.pin")

      header_button_arguments(:pin, label, pinned? ? :accent : :muted, "planner-discussion-pin")
        .deep_merge(aria: { pressed: pinned? })
    end

    def resolve_button_arguments
      if resolved?
        header_button_arguments(:"check-circle-fill", t("planner.discussion.reopen"), :success, "planner-discussion-toggle")
      else
        header_button_arguments(:"check-circle", t("planner.discussion.resolve"), :muted, "planner-discussion-toggle")
      end
    end

    def header_button_arguments(icon, label, color, test_selector)
      { icon:, color:, scheme: :invisible, size: :small, type: :submit, aria: { label: }, test_selector: }
    end
  end
end
