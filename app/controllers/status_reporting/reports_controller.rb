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
    load_and_authorize_with_permission_in_project :view_work_packages

    def index
      type = Type.status_report
      return render_404 unless @project.module_enabled?(:status_reporting) && type

      query_props = {
        f: [{ n: "type", o: "=", v: [type.id.to_s] }],
        t: "dueDate:desc,id:desc",
        is: false
      }

      redirect_to project_work_packages_path(@project, query_props: query_props.to_json)
    end
  end
end
