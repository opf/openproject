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

module WorkPackages
  module Import
    module CSV
      class ImportService
        include Redmine::I18n

        # What the caller is handed once every row has been walked.
        Report = Data.define(
          :row_count,           # data rows the file held, header and blank rows excluded
          :created_count,       # work packages created; short of row_count means nothing was kept
          :query_id,            # saved view listing the created work packages, nil unless all were kept
          :account_count,       # distinct users the rows named as assignee, accountable or author
          :dated_count,         # work packages that came out with a start or a finish date
          :counts_by_attribute, # attribute name => value name => how many were created with it
          :problems,            # RowMapper::Problem, in row order
          :available_values,    # attribute name => the names the project offers, for an unknown value
          :created_ids          # ids of the created work packages, in row order
        )

        COUNTED = %i[type status priority category].freeze

        CONTRACT_ATTRIBUTES = { target_versions: :version, categories: :category }.freeze

        # What a run accumulates while it walks the rows, before it is turned into a Report.
        Progress = Struct.new(
          :created_count,       # work packages created
          :counts_by_attribute, # attribute name => value name => how many were created with it
          :problems,            # RowMapper::Problem, in row order
          :account_ids,         # users the rows named as assignee, accountable or author
          :dated_count,         # work packages that came out with a start or a finish date
          :created_ids          # ids of the created work packages, in row order
        )
        private_constant :Progress

        def initialize(user:, project:)
          @user = user
          @project = project
        end

        def call(rows:, dry_run: false)
          report = nil

          WorkPackage.transaction do
            report = silently { import(rows) }

            raise ActiveRecord::Rollback if incomplete?(report) || dry_run

            report = report.with(query_id: saved_view(report.created_ids))
          end

          incomplete?(report) ? ServiceResult.failure(result: report) : ServiceResult.success(result: report)
        end

        private

        attr_reader :user, :project

        def incomplete?(report)
          report.problems.any? || report.created_count != report.row_count
        end

        def silently(&)
          Journal::NotificationConfiguration.with(false) do
            Journal::EventConfiguration.with(false, &)
          end
        end

        def import(rows)
          mapper = RowMapper.new(project:, rows:)

          progress = Progress.new(created_count: 0, counts_by_attribute: {}, problems: [],
                                  account_ids: Set.new, dated_count: 0, created_ids: [])
          rows.each { |row| import_row(row, mapper, progress) }

          report(rows.size, progress, mapper.available_values)
        end

        def report(row_count, progress, available_values)
          Report.new(row_count:,
                     created_count: progress.created_count,
                     query_id: nil,
                     account_count: progress.account_ids.size,
                     dated_count: progress.dated_count,
                     counts_by_attribute: progress.counts_by_attribute,
                     problems: progress.problems,
                     available_values:,
                     created_ids: progress.created_ids)
        end

        def import_row(row, mapper, progress)
          mapped = mapper.call(row)
          return progress.problems.concat(rejected(row, mapped.result)) if mapped.failure?

          record(create_work_package(mapped.result.attributes), row, mapped.result.columns, progress)
        end

        def rejected(row, mapped)
          mapped.problems + remaining_problems(row, mapped)
        end

        def remaining_problems(row, mapped)
          reported = mapped.problem_attributes
          return [] if reported.include?(:type)

          contract_problems(row, validate_work_package(mapped.attributes).errors)
            .reject { |problem| reported.include?(problem.attribute&.to_sym) }
        end

        def record(created, row, columns, progress)
          if created.success?
            progress.created_count += 1
            progress.created_ids << created.result.id
            write_columns(created.result, columns)
            mark_as_imported(created.result, columns)
            summarize(progress, created.result, columns)
          else
            progress.problems.concat(problems_for(row, created.errors))
          end
        end

        def write_columns(work_package, columns)
          return if columns.empty?

          work_package.update_columns(columns)
          correct_creation_journal(work_package, columns)
        end

        def correct_creation_journal(work_package, columns)
          journal = work_package.journals.first
          return if journal.nil?

          changes = journal_columns(columns)
          journal.update_columns(changes) if changes.any?

          data_changes = journal_data_columns(columns)
          journal.data.update_columns(data_changes) if data_changes.any?
        end

        def journal_columns(columns)
          created_at = columns[:created_at]
          dates = created_at ? { created_at:, updated_at: created_at } : {}

          columns.slice(:author_id).transform_keys(author_id: :user_id).merge(dates)
        end

        def journal_data_columns(columns)
          created_at = columns[:created_at]
          dates = created_at ? { updated_at: created_at, validity_period: (created_at..) } : {}

          columns.slice(:author_id).merge(dates)
        end

        def create_work_package(attributes)
          WorkPackages::CreateService.new(user:, contract_options:).call(project:, **attributes)
        end

        def validate_work_package(attributes)
          WorkPackages::SetAttributesService
            .new(user:, model: WorkPackage.new, contract_class: WorkPackages::CreateContract, contract_options:)
            .call(project:, **attributes)
        end

        # No column carries a custom field, so holding a row to a required one would make every type
        # that has one impossible to import. The field is left empty instead.
        def contract_options = { skip_custom_field_validation: true }

        # The activity tab renders no details for a creation journal, so the mark needs an entry of
        # its own. It is written as the system user because an entry by the importing user would be
        # aggregated into the creation journal it follows.
        def mark_as_imported(work_package, columns)
          work_package.add_journal(user: User.system, notes: "", cause: Journal::CausedByImport.new(csv: true))
          work_package.save_journals

          restore_update_time(work_package, columns)
        end

        # Journalizing stamps the work package with the time the entry was written, which must not
        # displace the Updated on the row gave it.
        def restore_update_time(work_package, columns)
          return if columns[:updated_at].blank?

          work_package.update_column(:updated_at, columns[:updated_at])
        end

        def saved_view(ids)
          query = Query.new(name: view_name, project:, user:, public: false, include_subprojects: false)
          query.add_filter("id", "=", ids.map(&:to_s))

          User.execute_as(user) do
            next unless query.save

            View.create!(query:, type: "work_packages_table")
            query.id
          end
        end

        def view_name = I18n.t("work_packages.import.csv.view_name", datetime: format_time(Time.current))

        def summarize(progress, work_package, columns)
          count_values(progress.counts_by_attribute, work_package)
          progress.account_ids.merge(account_ids(work_package, columns))
          progress.dated_count += 1 if work_package.start_date || work_package.due_date
        end

        # The author the row did not name is the importing user, who was not matched from the file
        # and is not one of the accounts it brought with it.
        def account_ids(work_package, columns)
          [work_package.assigned_to_id, work_package.responsible_id, columns[:author_id]].compact
        end

        def count_values(counts_by_attribute, work_package)
          COUNTED.each do |attribute|
            name = work_package.public_send(attribute)&.name
            next if name.nil?

            per_value = (counts_by_attribute[attribute.to_s] ||= {})
            per_value[name] = per_value.fetch(name, 0) + 1
          end
        end

        def problems_for(row, errors)
          problems = contract_problems(row, errors)

          problems.presence || [unexplained(row)]
        end

        def unexplained(row)
          RowMapper::Problem.new(row: row.number,
                                 attribute: nil,
                                 value: nil,
                                 message: I18n.t("work_packages.import.csv.row.not_created"))
        end

        def contract_problems(row, errors)
          errors.map do |error|
            attribute = csv_attribute(error.attribute)

            RowMapper::Problem.new(row: row.number,
                                   attribute: attribute&.to_s,
                                   value: attribute && row.values[attribute],
                                   message: attribute ? error.message : error.full_message)
          end
        end

        def csv_attribute(name)
          candidate = name.to_s.delete_suffix("_id").to_sym
          candidate = CONTRACT_ATTRIBUTES.fetch(candidate, candidate)

          candidate if HeaderMap::ATTRIBUTES.include?(candidate)
        end
      end
    end
  end
end
