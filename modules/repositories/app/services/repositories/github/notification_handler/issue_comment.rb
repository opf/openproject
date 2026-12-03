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

module Repositories::Github
  module NotificationHandler
    class IssueComment
      include Repositories::NotificationHandlerHelper

      HANDLED_ACTIONS = %w[
        created
        edited
      ].freeze

      def process(params)
        payload = wrap_payload(params)
        return unless handled?(payload)

        provider = Repositories::Provider.find(payload.repository_provider_id)
        webhook_user = webhook_user(payload)
        new_work_packages = newly_mentioned_work_packages(payload, provider, webhook_user)
        return if new_work_packages.empty?

        upsert_service.call(payload.issue, repository: payload.repository, provider:, work_packages: new_work_packages)
        comment_on_referenced_work_packages(new_work_packages, webhook_user, note(payload))
      end

      private

      def handled?(payload) = HANDLED_ACTIONS.include?(payload.action) && payload.issue.pull_request?

      def webhook_user(payload) = User.active.find_by(id: payload.open_project_user_id)

      def newly_mentioned_work_packages(payload, provider, webhook_user)
        mentioned = find_mentioned_work_packages(payload.comment.body, webhook_user, "note")
        linked = upsert_service.find(payload.issue, provider:)&.work_packages.to_a
        mentioned - linked
      end

      def upsert_service
        @upsert_service ||= Repositories::Github::UpsertPartialMergeRequestService.new
      end

      def note(payload)
        issue = payload.issue
        I18n.t("repositories.github.pull_request_comment.referenced",
               pr_number: issue.number,
               pr_title: issue.title,
               pr_url: issue.pull_request.html_url,
               repository: payload.repository.full_name,
               repository_url: payload.repository.html_url,
               author: issue.user.login,
               author_url: issue.user.html_url)
      end
    end
  end
end
