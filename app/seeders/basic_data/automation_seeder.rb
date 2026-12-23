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

module BasicData
  # Seeds the built-in automation handling work package artefacts: on a status
  # change, export the type artefact and re-upload the creation-wizard artefact.
  # Idempotent via the identifier, so re-running the seeders on deploy is a no-op
  # once it exists.
  class AutomationSeeder < Seeder
    IDENTIFIER = "work_package_status_artefacts"

    def seed_data!
      Automation.create!(
        identifier: IDENTIFIER,
        name: I18n.t("automations.builtins.work_package_status_artefacts"),
        triggers: [Automations::Triggers::StatusChanged.new],
        actions: [
          Automations::Actions::ExportArtefactOnStatusChange.new,
          Automations::Actions::ReuploadCreationWizardArtefact.new
        ]
      )
    end

    def applicable?
      Automation.where(identifier: IDENTIFIER).none?
    end

    def not_applicable_message
      "Skipping the #{IDENTIFIER} automation as it already exists"
    end
  end
end
