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

module Import
  class JiraFetchUsersJob < ApplicationJob
    include JiraJobLogging

    self.jira_object_type = "user"

    # Wiki markup fields that are migrated, so their mentions have to resolve to imported users.
    MENTION_SOURCE_FIELDS = %w[description environment].freeze

    def text
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title")
    end

    def perform(jira_import_id)
      jira_import = Import::JiraImport.find(jira_import_id)
      user_keys, mention_usernames = collect_user_to_import(jira_import)
      resolve_mention_user_keys(mention_usernames, user_keys, jira_import.client)
      upsert_data = build_users_upsert_data(user_keys, jira_import)
      Import::JiraUser.upsert_all(upsert_data, unique_by: %i[jira_import_id origin_id]) if upsert_data.present?
    end

    private

    def collect_user_to_import(jira_import)
      user_keys = Set.new
      mention_usernames = Set.new
      JiraIssue.where(jira_import:).find_each do |issue|
        collect_user_keys_from_issue(user_keys, mention_usernames, issue)
      end
      collect_component_lead_user_keys(user_keys, jira_import)
      [user_keys, mention_usernames]
    end

    def collect_component_lead_user_keys(user_keys, jira_import)
      JiraComponent.where(jira_import:).find_each do |component|
        next unless component.payload["assigneeType"] == "COMPONENT_LEAD"

        lead_key = component.payload.dig("lead", "key")
        user_keys << lead_key if lead_key.present?
      end
    end

    def collect_user_keys_from_issue(user_keys, mention_usernames, issue)
      payload = issue.payload["fields"]
      collect_field_user_keys(user_keys, mention_usernames, payload)
      collect_comment_user_keys(user_keys, mention_usernames, payload)
      collect_attachment_user_keys(user_keys, payload)
      collect_worklog_user_keys(user_keys, payload)
      collect_changelog_user_keys(user_keys, issue)
      collect_watchers_user_keys(user_keys, issue)
    end

    def collect_field_user_keys(user_keys, mention_usernames, payload)
      payload
        .slice("creator", "reporter", "assignee")
        .each_value { |v| user_keys << v["key"] if v.present? }
      MENTION_SOURCE_FIELDS.each { |field| collect_markup_mentions(payload[field], mention_usernames) }
    end

    def collect_comment_user_keys(user_keys, mention_usernames, payload)
      payload.dig("comment", "comments").each do |c|
        user_keys << c.dig("author", "key")
        collect_markup_mentions(c["body"], mention_usernames)
      end
    end

    def collect_attachment_user_keys(user_keys, payload)
      (payload["attachment"] || []).each do |attachment|
        key = attachment.dig("author", "key")
        user_keys << key if key.present?
      end
    end

    def collect_worklog_user_keys(user_keys, payload)
      (payload.dig("worklog", "worklogs") || []).each do |worklog|
        key = worklog.dig("author", "key")
        user_keys << key if key.present?
      end
    end

    def resolve_mention_user_keys(mention_usernames, user_keys, jira_client)
      mention_usernames.compact.each do |username|
        user = jira_client.user_by_username(username:)
        user_keys << user["key"] if user.present?
      rescue Import::JiraClient::ApiError => e
        with_log_context(jira_object_id_or_name: username) do
          message = "Could not resolve mentioned user '#{username}': #{e.message}"
          if e.status == 404
            Rails.logger.warn("#{message} - skipping")
          else
            raise message
          end
        end
      end
    end

    def collect_changelog_user_keys(user_keys, issue)
      (issue.payload.dig("changelog", "histories") || []).each do |entry|
        user_keys << entry.dig("author", "key") if entry.dig("author", "key").present?
      end
    end

    def collect_watchers_user_keys(user_keys, issue)
      issue.payload.fetch("watchers", []).each { |watcher| user_keys << watcher["key"] if watcher["key"].present? }
    end

    def collect_markup_mentions(text, mention_usernames)
      ast = JiraWikiMarkup::Parser.new(text).parse
      collect_mentions_from_node(ast, mention_usernames)
    end

    def collect_mentions_from_node(node, mention_usernames)
      mention_usernames << node.username if node.is_a?(JiraWikiMarkup::Nodes::Mention)

      child_nodes(node).each { |child| collect_mentions_from_node(child, mention_usernames) }
    end

    # The nodes that do not simply hold :children each nest their content differently.
    def child_nodes(node)
      case node
      when JiraWikiMarkup::Nodes::List
        node.items
      when JiraWikiMarkup::Nodes::ListItem
        [*node.children, node.sublist].compact
      when JiraWikiMarkup::Nodes::Table
        [node.header, node.rows].flatten.compact
      when JiraWikiMarkup::Nodes::MultiLineBlockQuote
        node.lines.flatten
      else
        node.respond_to?(:children) ? node.children : []
      end
    end

    def build_users_upsert_data(user_keys, jira_import)
      jira_client = jira_import.client
      updated_at = Time.zone.now
      created_at = updated_at
      user_keys.compact.filter_map do |jira_user_key|
        build_user_upsert_data(
          jira_user_key,
          created_at,
          updated_at,
          jira_import,
          jira_client
        )
      end
    end

    def build_user_upsert_data(jira_user_key, created_at, updated_at, jira_import, jira_client)
      with_log_context(jira_object_id_or_name: jira_user_key) do
        Rails.logger.debug "Fetched user"
      end
      # here we send a direct user request to get group memberships
      # which are not returned by users_search endpoint
      jira_user_by_key = jira_client.user_by_key(key: jira_user_key)
      {
        payload: jira_user_by_key,
        jira_import_id: jira_import.id,
        origin_id: jira_user_key,
        created_at:,
        updated_at:
      }
    rescue JiraClient::ApiError => e
      with_log_context(jira_object_id_or_name: jira_user_key) do
        if e.status == 404
          # The user for jira_user_key was not found, this may happen for a user in the Jira issue history
          # no longer available in the Jira instance
          Rails.logger.warn "User data for user key #{jira_user_key} not found (#{e.message}), skipping"
          nil
        else
          raise "Error fetching user data for user key #{jira_user_key}: #{e.message}"
        end
      end
    end
  end
end
