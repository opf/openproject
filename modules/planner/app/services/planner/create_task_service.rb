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
  class CreateTaskService
    def initialize(user:, project:)
      @user = user
      @project = project
    end

    def call(subject:, work_package: nil, text_anchor: nil, day_part: nil, date: user.today, description: nil)
      subject, work_package = take_over_reference(subject.to_s.strip) unless work_package

      create_task(subject: subject.to_s.strip.presence || default_subject(work_package, text_anchor),
                  description: description.presence,
                  start_date: date,
                  due_date: date,
                  **DayPartField.find.attributes_for(day_part))
        .on_success { |call| TaskLink.create!(user:, task: call.result, work_package:, text_anchor:) if work_package }
    end

    private

    attr_reader :user, :project

    def default_subject(work_package, text_anchor)
      text_anchor&.quote&.truncate(MessageTitle::MAX_LENGTH, separator: " ") || work_package&.subject.to_s
    end

    def create_task(**attributes)
      WorkPackages::CreateService
        .new(user:)
        .call(project:, type: project.project_types.first.type, **attributes)
    end

    def take_over_reference(subject)
      reference = TypedReference.new(subject)
      work_package = reference.work_package_for(user)

      work_package ? [reference.remaining_text, work_package] : [subject, nil]
    end
  end
end
