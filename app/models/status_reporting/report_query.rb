# frozen_string_literal: true

#-- copyright
# OpenProject is an open source project management software.
# Copyright (C) the OpenProject GmbH
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License version 3.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module StatusReporting
  class ReportQuery
    include Queries::BaseQuery
    include Queries::UnpersistedQuery

    class ReporterFilter < Queries::WorkPackages::Filter::ReporterFilter
      def allowed_values
        context.reporters.map { |reporter| [reporter.name, reporter.id.to_s] }
      end
    end

    Queries::Register.register(self) do
      filter Queries::WorkPackages::Filter::StatusFilter
      filter ReporterFilter
    end

    attr_accessor :project, :report_type

    def self.model = WorkPackage

    def default_scope
      WorkPackage.visible(user).where(project:, type: report_type)
    end

    def reporters
      @reporters ||= User.where(id: default_scope.select(:reporter_id)).order(:lastname, :firstname).to_a
    end

    protected

    def apply_filters(scope)
      filters.reduce(scope) { |relation, filter| relation.where(filter.where) }
    end

    def apply_orders(scope)
      scope.order(WorkPackage.arel_table[:due_date].desc.nulls_last, id: :desc)
    end
  end
end
