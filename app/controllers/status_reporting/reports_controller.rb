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
  class ReportsController < ApplicationController
    include PaginationHelper

    menu_item :status_reporting
    load_and_authorize_with_permission_in_project :view_work_packages

    def index
      @report_type = Type.status_report
      return render_404 unless @project.module_enabled?(:status_reporting) && @report_type

      @query = ParamsToQueryService.new(WorkPackage, current_user, query_class: ReportQuery).call(params.permit(:filters))
      @query.project = @project
      @query.report_type = @report_type
      @reports = paginate_within_bounds(@query.results.includes(:status))
    rescue Queries::ParamsParser::MalformedParameterError => e
      render_400(message: e.message)
    end
  end
end
