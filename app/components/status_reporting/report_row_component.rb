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
  class ReportRowComponent < OpPrimer::BorderBoxRowComponent
    def row_css_id
      ActionView::RecordIdentifier.dom_id(model)
    end

    def subject
      render(Primer::Beta::Link.new(href: work_package_path(model), font_weight: :bold)) { model.subject }
    end

    def status
      render(WorkPackages::StatusLabelComponent.new(status: model.status))
    end

    def period
      render(Primer::Beta::Text.new(color: :subtle)) { formatted_period }
    end

    private

    def formatted_period
      return "–" unless model.start_date || model.due_date

      [model.start_date, model.due_date].map { |date| date ? helpers.format_date(date) : "–" }.join(" – ")
    end
  end
end
