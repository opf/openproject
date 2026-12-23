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
  module JiraCustomField
    # Distributes the options of a Jira field over custom fields. A custom field can offer different options per project,
    # but not per type. So if the options differ by issue type within a project, most issue types share one custom field,
    # and each issue type with other options gets its own.
    #
    # context_groups: the options Jira reported, as persisted by Import::JiraFetchCustomFieldJob
    # used_options:   the options imported issues hold, as [[option, [scope, ...]], ...]
    # scopes:         where imported issues use the field, as [[project_key, jira_project_id, issuetype_id], ...]
    class OptionSets
      # issuetype_ids is nil if the custom field is used for all issue types. exception_issuetype_id is only set if the
      # custom field exists for a single issue type with other options than most.
      OptionSet = Data.define(:issuetype_ids, :exception_issuetype_id, :allowed_values, :allowed_values_by_project) do
        def for_issuetype?(issuetype_id)
          issuetype_ids.nil? || issuetype_ids.include?(issuetype_id)
        end
      end

      # Merges options with the same label, including their children. The first spelling wins.
      def self.merge(options)
        options.each_with_object({}) do |option, merged|
          key = OptionLabel.key(option["value"])
          next if key.empty?

          existing = merged[key]
          children = merge(Array(existing&.dig("children")) + Array(option["children"]))
          merged[key] = existing || option
          merged[key] = merged[key].merge("children" => children) if children.any?
        end.values
      end

      def initialize(context_groups:, used_options:, scopes:)
        @context_groups = context_groups
        @used_options = used_options
        @scopes = scopes
      end

      def to_a
        return [] if scopes.empty?

        default_issuetype_ids, exception_ids = default_and_exceptions
        return [build_option_set(default_issuetype_ids, issuetype_ids: nil)] if exception_ids.empty?

        [build_option_set(default_issuetype_ids),
         *exception_ids.map { build_option_set([it], exception_issuetype_id: it) }]
      end

      private

      attr_reader :context_groups, :used_options, :scopes

      def build_option_set(ids, issuetype_ids: ids, exception_issuetype_id: nil)
        allowed_values_by_project = allowed_values_by_project(ids)

        OptionSet.new(issuetype_ids:,
                      exception_issuetype_id:,
                      allowed_values: self.class.merge(allowed_values_by_project.values.flatten(1)),
                      allowed_values_by_project:)
      end

      # The default are the options most issue types have in common. If several are equally common, the issue type created
      # first in Jira decides. Issue types Jira reports no options for do not need their own custom field.
      def default_and_exceptions
        reported, unreported = reported_signatures_by_issuetype.partition { |_, signatures| signatures.any? }
        groups = group_compatible_issuetypes(reported)
        default = groups.max_by.with_index { |issuetype_ids, index| [issuetype_ids.size, -index] } || []

        [default + unreported.map(&:first), (groups - [default]).flatten(1)]
      end

      # Issue types belong together unless Jira reports different options for them in the same project.
      def group_compatible_issuetypes(signatures_by_issuetype)
        signatures_by_issuetype.each_with_object([]) do |(issuetype_id, signatures), groups|
          group = groups.find { |candidate| compatible?(candidate[:signatures], signatures) }
          groups << (group = { issuetype_ids: [], signatures: {} }) if group.nil?

          group[:issuetype_ids] << issuetype_id
          group[:signatures].merge!(signatures)
        end.pluck(:issuetype_ids)
      end

      def compatible?(signatures, other_signatures)
        other_signatures.none? { |project_id, signature| signatures.fetch(project_id, signature) != signature }
      end

      # { issuetype_id => { jira_project_id => signature } }
      def reported_signatures_by_issuetype
        scopes.group_by(&:last).sort_by { |issuetype_id, _| issuetype_id.to_i }.to_h do |issuetype_id, issuetype_scopes|
          signatures = issuetype_scopes.filter_map do |scope|
            context_group = context_group_for(scope)
            [scope.second, ContextSignature.key(context_group["allowedValues"])] if context_group
          end

          [issuetype_id, signatures.to_h]
        end
      end

      # The options Jira reported for the project, plus those its issues hold although Jira no longer offers them.
      def allowed_values_by_project(issuetype_ids)
        scopes
          .select { |scope| issuetype_ids.include?(scope.last) }
          .group_by(&:second)
          .transform_values do |project_scopes|
            reported = project_scopes.filter_map { context_group_for(it) }.uniq.flat_map { it["allowedValues"] }
            used = project_scopes.flat_map { used_options_by_scope.fetch(it, []) }

            self.class.merge(reported + used)
          end
      end

      def context_group_for(scope)
        project_key, _jira_project_id, issuetype_id = scope

        context_groups.find do |context_group|
          applies?(context_group["projects"], project_key) && applies?(context_group["issuetypes"], issuetype_id)
        end
      end

      # An empty list means "applies to all projects" / "applies to all issue types".
      def applies?(list, value)
        list.blank? || list.include?(value)
      end

      def used_options_by_scope
        @used_options_by_scope ||= used_options.each_with_object({}) do |(option, option_scopes), by_scope|
          allowed_value = to_allowed_value(option)
          option_scopes.each { |scope| (by_scope[scope] ||= []) << allowed_value }
        end
      end

      # Issues hold the selected child of an option, while Jira reports all children it can have.
      def to_allowed_value(option)
        child = option["child"]
        { "value" => option["value"].to_s.strip, "children" => child.present? ? [to_allowed_value(child)] : [] }
      end
    end
  end
end
