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

Rails.application.configure do |application|
  application.config.to_prepare do
    Exports::Register.register do
      list WorkPackage, WorkPackage::Exports::CSV
      list WorkPackage, WorkPackage::PDFExport::WorkPackageListToPdf

      single WorkPackage, WorkPackage::PDFExport::WorkPackageToPdf
      single WorkPackage, WorkPackage::Exports::Markdown

      formatter WorkPackage, WorkPackage::Exports::Formatters::Markdown::Date
      formatter WorkPackage, WorkPackage::Exports::Formatters::Markdown::DateTime
      formatter WorkPackage, Exports::Formatters::CustomFieldMarkdown
      formatter WorkPackage, Exports::Formatters::XLS::CustomField
      formatter WorkPackage, Exports::Formatters::CustomField
      formatter WorkPackage, Exports::Formatters::PDF::CustomField
      formatter WorkPackage, Exports::Formatters::CustomComment
      formatter WorkPackage, WorkPackage::Exports::Formatters::PDF::CompoundDoneRatio
      formatter WorkPackage, WorkPackage::Exports::Formatters::PDF::CompoundHours
      formatter WorkPackage, WorkPackage::Exports::Formatters::CSV::DoneRatio
      formatter WorkPackage, WorkPackage::Exports::Formatters::XLS::Hours
      formatter WorkPackage, WorkPackage::Exports::Formatters::PDF::Date
      formatter WorkPackage, WorkPackage::Exports::Formatters::PDF::Days
      formatter WorkPackage, WorkPackage::Exports::Formatters::XLS::DoneRatio
      formatter WorkPackage, WorkPackage::Exports::Formatters::XLS::Duration
      formatter WorkPackage, WorkPackage::Exports::Formatters::PDF::Hours
      formatter WorkPackage, WorkPackage::Exports::Formatters::Id
      formatter WorkPackage, WorkPackage::Exports::Formatters::Labels
      formatter WorkPackage, WorkPackage::Exports::Formatters::Categories
      formatter WorkPackage, WorkPackage::Exports::Formatters::XLS::Id
      formatter WorkPackage, WorkPackage::Exports::Formatters::ProjectPhase
      formatter WorkPackage, WorkPackage::Exports::Formatters::TargetVersions
      formatter WorkPackage, WorkPackage::Exports::Formatters::ObservedInVersions
      formatter WorkPackage, WorkPackage::Exports::Formatters::XLS::TypedAttribute

      list Project, Projects::Exports::CSV
      list Project, Projects::Exports::PDF
      formatter Project, Exports::Formatters::XLS::CustomField
      formatter Project, Exports::Formatters::CustomField
      formatter Project, Exports::Formatters::PDF::CustomField
      formatter Project, Projects::Exports::Formatters::CustomComment
      formatter Project, Projects::Exports::Formatters::Status
      formatter Project, Projects::Exports::Formatters::Description
      formatter Project, Projects::Exports::Formatters::PDF::Public
      formatter Project, Projects::Exports::Formatters::PDF::Active
      formatter Project, Projects::Exports::Formatters::PDF::Favorited
      formatter Project, Projects::Exports::Formatters::PDF::RequiredDiskSpace
      formatter Project, Projects::Exports::Formatters::ProjectPhase
      formatter Project, Projects::Exports::Formatters::XLS::TypedAttribute
    end

    WorkPackage::Exports::Attributes.add_attribute_visibility_check(:project_phase) do |work_package|
      User.current.allowed_in_project?(:view_project_phases, work_package.project) &&
        work_package.project.phases.active.any?
    end

    WorkPackage::Exports::Attributes.add_attribute_visibility_check(:parent) do |work_package|
      work_package.parent.nil? || work_package.parent.visible?(User.current)
    end
  end
end
