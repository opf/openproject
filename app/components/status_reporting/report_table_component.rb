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
  class ReportTableComponent < OpPrimer::BorderBoxTableComponent
    columns :subject, :status, :period
    main_column :subject

    def row_class = ReportRowComponent

    def headers
      [
        [:subject, { caption: t("attributes.subject") }],
        [:status, { caption: t(:label_status) }],
        [:period, { caption: t(:label_date) }]
      ]
    end

    def container_id = "status-reports-table"

    def mobile_title = t(:project_module_status_reporting)

    def blank_icon = :checklist
  end
end
