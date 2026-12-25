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
  # Creates the records behind to-dos once per instance and remembers them in the module's settings.
  class SetupService
    Setup = Data.define(:type, :role)

    # Without "Manage work package relations", a to-do cannot be related to a shared work package, which
    # would reveal it there (see TaskLink).
    ROLE_PERMISSIONS = %i[
      view_project
      view_work_packages
      add_work_packages
      edit_work_packages
      change_work_package_status
      delete_work_packages
      add_work_package_comments
      edit_own_work_package_comments
      add_work_package_attachments
      view_work_package_watchers
      export_work_packages
      save_queries
      manage_public_queries
      show_board_views
      manage_board_views
      view_meetings
      create_meetings
      edit_meetings
      delete_meetings
      send_meeting_invites_and_outcomes
      manage_agendas
      manage_outcomes
      view_documents
      manage_documents
      view_wiki_pages
      view_wiki_edits
      edit_wiki_pages
      manage_wiki
    ].freeze

    FORM_REVISION = 1

    def self.up_to_date? = BuiltIn.form_revision == FORM_REVISION

    def call
      OpenProject::Mutex.with_advisory_lock(TypeVariant, "planner_setup") do
        # Every user's planner shares these, so they are named in the instance's language rather than
        # in the language of whoever happens to open My planner first.
        I18n.with_locale(Setting.default_language) do
          BuiltIn.unlock { ServiceResult.success(result: Setup.new(type:, role:)) }
        end
      end
    end

    private

    def type
      (Type.find_by(id: BuiltIn.type_id) || create_type).tap do |type|
        configure_form(type.default_variant.form_configuration) unless self.class.up_to_date?
      end
    end

    # Everything else a to-do needs, its title and notes, is not part of the configurable form.
    def configure_form(form_configuration)
      day_part = "custom_field_#{BuiltIn.day_part_field_id}"

      form_configuration.attribute_groups = [[I18n.t("planner.form_group"), ["date", day_part]]]
      form_configuration.save!
      BuiltIn.remember(form_revision: FORM_REVISION)
    end

    def create_type
      field = WorkPackageCustomField.for_semantic_key(:day_part) || create_day_part_field

      Type.create!(name: available_name(Type, I18n.t("planner.type_name"))).tap do |type|
        variant = type.default_variant
        BuiltIn.remember(type_id: type.id,
                         workflow_id: variant.workflow_id,
                         form_configuration_id: variant.form_configuration_id,
                         day_part_field_id: field.id)
      end
    end

    def role
      existing = ProjectRole.find_by(id: BuiltIn.role_id)
      return create_role unless existing

      existing.tap { it.add_permission!(*(ROLE_PERMISSIONS - it.permissions)) }
    end

    def create_role
      ProjectRole.create!(name: available_name(Role, I18n.t("planner.role_name")), permissions: ROLE_PERMISSIONS)
        .tap { BuiltIn.remember(role_id: it.id) }
    end

    def create_day_part_field
      WorkPackageCustomField.create!(
        name: available_name(WorkPackageCustomField, I18n.t("planner.day_part.name")),
        field_format: "list",
        possible_values: DayPartField::DAY_PARTS.map { I18n.t("planner.day_part.#{it}") },
        semantic_key: :day_part
      )
    end

    # Names are unique, and the instance may already use ours, such as a "Day part" field of its own.
    def available_name(model, name)
      model.exists?(["LOWER(name) = LOWER(?)", name]) ? "#{name} (#{I18n.t(:label_planner)})" : name
    end
  end
end
