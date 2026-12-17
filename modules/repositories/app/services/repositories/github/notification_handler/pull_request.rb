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
    class PullRequest
      include Repositories::NotificationHandlerHelper

      COMMENT_ACTIONS = %w[
        closed
        opened
        ready_for_review
        referenced
        reopened
      ].freeze # TODO: check whether GitHub sends a "referenced" action at all, it is not documented for pull_request events

      def process(params)
        payload = wrap_payload(params)
        provider = Repositories::Provider.find(payload.repository_provider_id)
        webhook_user = webhook_user(payload)

        mentioned = mentioned_work_packages(payload, webhook_user)
        already_referenced = linked_work_packages(payload, provider)

        merge_request = upsert_service.call(payload.pull_request, provider:, work_packages: mentioned)
        return if merge_request.nil?

        comment_on_referenced_work_packages(work_packages_to_comment_on(payload.action, mentioned, already_referenced),
                                            webhook_user,
                                            note(payload))
      end

      private

      def webhook_user(payload) = User.active.find_by(id: payload.open_project_user_id)

      def mentioned_work_packages(payload, webhook_user)
        find_mentioned_work_packages(payload.pull_request.body, webhook_user, "note")
      end

      def linked_work_packages(payload, provider)
        upsert_service.find(payload.pull_request, provider:)&.work_packages.to_a
      end

      def upsert_service
        @upsert_service ||= Repositories::Github::UpsertMergeRequestService.new
      end

      def work_packages_to_comment_on(action, mentioned, already_referenced)
        case action
        when "edited" then mentioned - already_referenced
        when *COMMENT_ACTIONS then mentioned
        else []
        end
      end

      def note(payload)
        key = note_key(payload)
        return if key.nil?

        pull_request = payload.pull_request
        I18n.t("repositories.github.pull_request_comment.#{key}",
               pr_number: pull_request.number,
               pr_title: pull_request.title,
               pr_url: pull_request.html_url,
               repository: payload.repository.full_name,
               repository_url: payload.repository.html_url,
               **actor_params(key, pull_request))
      end

      def actor_params(key, pull_request)
        if key == "merged"
          { merged_by: pull_request.merged_by.login, merged_by_url: pull_request.merged_by.html_url }
        else
          { author: pull_request.user.login, author_url: pull_request.user.html_url }
        end
      end

      def note_key(payload)
        case payload.action
        when "edited" then "referenced"
        when "closed" then payload.pull_request.merged ? "merged" : "closed"
        when *COMMENT_ACTIONS then payload.action
        end
      end
    end
  end
end
