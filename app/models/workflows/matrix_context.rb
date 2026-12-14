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

module Workflows
  class MatrixContext
    include WorkPackageTypes::VariantRoutes

    TABS = %w[always author assignee].freeze
    DEFAULT_TAB = "always"

    attr_reader :workflow, :variant, :scope_project

    def initialize(workflow:, variant: nil, scope_project: nil, tab: nil, role_ids: nil, status_ids: nil,
                   displayed_status_ids: nil, readonly: false, wizard: false)
      @workflow = workflow
      @variant = variant
      @scope_project = scope_project
      @readonly = readonly
      @wizard = wizard
      @requested_tab = tab
      @requested_role_ids = role_ids
      @requested_status_ids = with_default_status(status_ids_from(status_ids))
      @displayed_status_ids = status_ids_from(displayed_status_ids)
    end

    # Normalized, so that rendering, the status query and persistence cannot disagree
    # about which tab is being edited. The raw value is absent whenever the matrix is
    # opened without one.
    def tab
      @tab ||= TABS.include?(@requested_tab.to_s) ? @requested_tab.to_s : DEFAULT_TAB
    end

    # Rendering falls back to a default tab and roles. Persisting must not: a write without an
    # explicit tab and roles would rewrite transitions the user was never shown.
    def explicit_selection?
      TABS.include?(@requested_tab.to_s) &&
        requested_role_ids.any? &&
        roles.map(&:id).sort == requested_role_ids
    end

    def standalone? = variant.nil?

    def wizard? = @wizard

    def variant_tab? = !standalone? && !wizard?

    def readonly? = @readonly || variant_tab? || (wizard? && (reused? || project_variant?))

    def reused? = !workflow.used_by_one_variant?

    def project_variant? = variant&.project_id.present?

    def matrix_path(**)
      if standalone?
        routes.workflow_matrix_path(workflow, **)
      else
        variant_workflow_matrix_path(scope_project, variant, **wizard_params, **)
      end
    end

    def status_dialog_path(**)
      if standalone?
        routes.status_dialog_workflow_matrix_path(workflow, **)
      else
        status_dialog_variant_workflow_matrix_path(variant, **wizard_params, **)
      end
    end

    def confirm_statuses_path(**)
      if standalone?
        routes.confirm_statuses_workflow_matrix_path(workflow, **)
      else
        confirm_statuses_variant_workflow_matrix_path(variant, **wizard_params, **)
      end
    end

    def copy_path(**)
      return routes.new_workflow_copy_path(workflow, **) if standalone?

      new_variant_workflow_copy_path(variant, **wizard_params, **)
    end

    def eligible_roles
      @eligible_roles ||= Workflows::StatusTransition.ordered_eligible_roles
    end

    def used_roles
      @used_roles ||= Workflows::StatusTransition.used_roles(workflow)
    end

    def roles
      @roles ||= Workflows::StatusTransition.selected_roles(@requested_role_ids, workflow:)
    end

    # The dialogs forward these, so they must never fall back to the saved statuses the way
    # #statuses does.
    attr_reader :requested_status_ids

    # The axes of the matrix. The author and assignee tabs only add transitions to the default
    # tab's, so an empty one is left to its blankslate instead of a lone default status.
    def statuses
      @statuses ||= if requested_status_ids.present?
                      Status.where(id: requested_status_ids).order(:position)
                    elsif readonly? || tab != DEFAULT_TAB
                      saved_statuses
                    else
                      saved_statuses.or(Status.where(id: default_status))
                    end
    end

    def default_status
      return @default_status if defined?(@default_status)

      @default_status = workflow.effective_default_status
    end

    # Statuses the dialog added but which have no transitions yet, so the matrix can
    # pre-check their pairs instead of rendering them indeterminate.
    def added_status_ids
      return [] if requested_status_ids.blank?

      # The default rides along with every selection, and on the author and assignee tabs it
      # has no transitions of its own: counting it as added would pre-check its whole row.
      @added_status_ids ||= requested_status_ids - saved_status_ids - [default_status&.id]
    end

    # Statuses that saving the pending selection would drop from the variant, deleting their
    # transitions along with them.
    def removed_status_ids
      return [] if requested_status_ids.blank?

      @removed_status_ids ||= saved_status_ids - requested_status_ids
    end

    # The removals of a single dialog turn, measured against the statuses the dialog was
    # rendered with instead of against the database. This is what the removal dialog asks
    # about: taking out a status that is not saved yet still counts, and a removal already
    # confirmed is not counted a second time.
    #
    # Only the dialog's own submit carries that baseline; every other request leaves this
    # empty, which is why #status_changes? compares against what is saved instead.
    def removed_displayed_status_ids
      @removed_displayed_status_ids ||= @displayed_status_ids - requested_status_ids
    end

    # Whether the pending selection differs from what is saved, which the matrix uses to
    # warn before navigating away.
    def status_changes?
      added_status_ids.any? || removed_status_ids.any?
    end

    def workflows
      @workflows ||= workflow
                       .status_transitions
                       .where(role_id: roles.map(&:id))
                       .select { belongs_to_tab?(it) }
    end

    private

    def routes = Rails.application.routes.url_helpers

    def wizard_params = wizard? ? { wizard: true } : {}

    def status_ids_from(ids)
      Array(ids).flatten.map(&:to_i)
    end

    def with_default_status(ids)
      return ids if ids.empty? || default_status.nil?

      ids | [default_status.id]
    end

    def requested_role_ids
      Array(@requested_role_ids).map(&:to_i).uniq.sort
    end

    def belongs_to_tab?(workflow)
      case tab
      when "author" then workflow.author
      when "assignee" then workflow.assignee
      else !workflow.author && !workflow.assignee
      end
    end

    def saved_statuses = roles.any? ? Status.where(id: saved_status_ids) : workflow.statuses

    # The baseline a pending selection is compared against: always what the selected roles
    # have saved, never the pending selection itself.
    def saved_status_ids
      @saved_status_ids ||= roles.flat_map { workflow.statuses(role: it, tab:).pluck(:id) }.uniq
    end
  end
end
