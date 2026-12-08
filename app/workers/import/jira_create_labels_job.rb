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
  class JiraCreateLabelsJob < ApplicationJob
    include Import::JiraJobLogging

    self.jira_object_type = "label"

    def text
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title")
    end

    def perform(jira_import_id)
      @jira_import = Import::JiraImport.find(jira_import_id)
      @system_user = User.system

      jira_label_names.each do |name|
        with_log_context(jira_object_id_or_name: name) { find_or_create_label(name) }
      end
    end

    private

    def jira_label_names
      Import::JiraIssue
        .where(jira_import_id: @jira_import.id)
        .where("jsonb_typeof(payload -> 'fields' -> 'labels') = 'array'")
        .joins("CROSS JOIN LATERAL jsonb_array_elements_text(payload -> 'fields' -> 'labels') AS jira_label(name)")
        .group("jira_label.name")
        .order(Arel.sql("COUNT(*) DESC, jira_label.name"))
        .pluck("jira_label.name")
        .filter_map { it.to_s.squish.presence }
        .uniq
        .group_by(&:downcase)
        .map { |_, variants| merge_case_variants(variants) }
    end

    def merge_case_variants(variants)
      kept, *merged = variants
      if merged.any?
        Rails.logger.warn "Merging jira labels differing only in case into \"#{kept}\": #{merged.join(', ')}"
      end
      kept
    end

    def find_or_create_label(name)
      label = @jira_import.references.find_or_create_op_leg_by_name(Label, name, jira_leg: nil) do
        create_label(name)
      end
      warn_about_case_merge(name, label) if label.name != name
    end

    def create_label(name)
      service_call = Labels::CreateService.new(user: @system_user).call(name:)
      raise service_call.message unless service_call.success?

      service_call.result
    end

    def warn_about_case_merge(name, label)
      Rails.logger.warn "Merging jira label \"#{name}\" into existing OpenProject label \"#{label.name}\" " \
                        "differing only in case"
    end
  end
end
