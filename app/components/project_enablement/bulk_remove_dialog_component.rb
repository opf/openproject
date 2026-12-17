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

module ProjectEnablement
  class BulkRemoveDialogComponent < ApplicationComponent
    include OpPrimer::ComponentHelpers
    include OpTurbo::Streamable

    DIALOG_ID = "project-enablement-remove-dialog"

    def initialize(definition:, projects:)
      super()

      @definition = definition
      @projects = projects
    end

    private

    attr_reader :definition, :projects

    def title = definition.t("bulk_remove.title", count:)

    def description = definition.t("bulk_remove.description", count:)

    def confirmation = definition.t("bulk_remove.confirmation", count:)

    def count = projects.size

    def form_arguments
      { action: definition.path(:destroy), method: :delete, data: { turbo: true, turbo_stream: true } }
    end
  end
end
