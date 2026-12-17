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

FactoryBot.define do
  factory :work_package do
    transient do
      custom_values { nil }
      days { WorkPackages::Shared::Days.for(self) }
      journals { nil }
      now { Time.zone.now }
      version { nil }
    end

    priority
    project factory: :project_with_types
    status
    # Semantic identifier and its sequence number always travel together (see
    # WorkPackage::SemanticIdentifier). Derive the sequence number from the
    # identifier ("PROJ-42" → 42) so specs only need to set the identifier, using
    # the same inversion as the functional code. An explicit sequence_number
    # override still wins.
    identifier { nil }
    sequence_number { identifier && WorkPackage::SemanticIdentifier.sequence_number_from_identifier(identifier) }
    sequence(:subject) { |n| "WorkPackage No. #{n}" }
    description { |i| "Description for '#{i.subject}'" }
    author factory: :user
    created_at { now }
    updated_at { now }
    start_date do
      # derive start date if due date and duration were provided
      next unless %i[due_date duration].all? { |field| __override_names__.include?(field) }

      due_date && duration && days.start_date(due_date.to_date, duration)
    end
    due_date do
      # derive due date if start date and duration were provided
      next unless %i[start_date duration].all? { |field| __override_names__.include?(field) }

      start_date && duration && days.due_date(start_date.to_date, duration)
    end
    duration { days.duration(start_date&.to_date, due_date&.to_date) }

    trait :is_milestone do
      type factory: :type_milestone
    end

    # Using this trait, the work package and its journal will appear to have been created
    # in the past (at the time of the created_at attribute).
    trait :created_in_past do
      updated_at { created_at }

      callback(:after_create) do |work_package|
        journal = work_package.journals.first
        journal.update_columns(created_at: work_package.created_at, updated_at: work_package.created_at)
        journal.data.update_columns(updated_at: work_package.created_at,
                                    validity_period: work_package.created_at..Float::INFINITY)
      end
    end

    callback(:after_build) do |work_package, evaluator|
      work_package.type ||= TestProf::FactoryBot.get_factory_default(:type) ||
                            enabled_types_of(work_package.project).first

      custom_values = evaluator.custom_values || {}

      if custom_values.is_a? Hash
        custom_values.each_pair do |custom_field_id, values|
          Array(values).each do |value|
            work_package.custom_values.build custom_field_id:, value:
          end
        end
      else
        custom_values.each { |cv| work_package.custom_values << cv }
      end
    end

    callback(:after_stub) do |wp, evaluator|
      unless wp.type_id || evaluator.overrides?(:type) || wp.project.nil?
        wp.type = enabled_types_of(wp.project).first
      end
    end

    # The persistence services mirror version_id into a kind: "target" join row,
    # so every saved work package with a version also has one. Factories skip
    # the services, so the row is created here to match.
    callback(:after_create) do |work_package, evaluator|
      if evaluator.version
        work_package.work_package_versions.find_or_create_by!(version_id: evaluator.version.id, kind: "target")
      end
    end

    callback(:after_create) do |work_package, evaluator|
      if evaluator.journals.present?
        work_package.journals.destroy_all

        evaluator.journals.each_with_index do |(timestamp, attributes), version|
          work_package_attributes = work_package.attributes.except("id")

          journal_attributes = attributes
                                 .extract!(*Journal.attribute_names.map(&:to_sym) + %i[user])
                                 .reverse_merge(journable: work_package,
                                                created_at: timestamp,
                                                updated_at: timestamp,
                                                user: work_package.author,
                                                version: version + 1,
                                                notes: "")

          category_ids = attributes.delete(:category_ids) ||
                         (attributes.key?(:category_id) && [attributes[:category_id]].compact) ||
                         work_package.work_package_categories.map(&:category_id)
          category_attributes = category_ids.map { { category_id: it } }

          data_attributes = work_package_attributes
                              .extract!(*Journal::WorkPackageJournal.journaled_attributes.map(&:to_s))
                              .symbolize_keys
                              .merge(attributes)

          # Does not yet support overwriting the custom values via the provided attributes.
          work_package_cv_attributes = work_package.custom_values.map { it.attributes.slice("custom_field_id", "value") }
          version_attributes = work_package.work_package_versions.where(kind: "target")
                                           .map { it.attributes.slice("version_id", "kind") }

          create(:work_package_journal,
                 **journal_attributes,
                 data: build(:journal_work_package_journal, data_attributes),
                 customizable_journals: work_package_cv_attributes.map { build(:journal_customizable_journal, it) },
                 work_package_version_journals: version_attributes.map { build(:journal_work_package_version_journal, it) },
                 work_package_category_journals: category_attributes.map { build(:journal_work_package_category_journal, it) })
        end

        work_package.journals.reload

        work_package.update_columns(created_at: work_package.journals.minimum(:created_at),
                                    updated_at: work_package.journals.maximum(:updated_at))
      end
    end

    callback(:after_stub, :after_build) do |work_package, _evaluator|
      if work_package.estimated_hours.present? &&
          work_package.remaining_hours.present? &&
          work_package.done_ratio.nil? &&
          work_package.estimated_hours >= work_package.remaining_hours
        work_package.done_ratio = (work_package.estimated_hours - work_package.remaining_hours) \
          / work_package.estimated_hours.to_f * 100
      end
      if work_package.derived_estimated_hours.present? &&
          work_package.derived_remaining_hours.present? &&
          work_package.derived_done_ratio.nil? &&
          work_package.derived_estimated_hours >= work_package.derived_remaining_hours
        work_package.derived_done_ratio = (work_package.derived_estimated_hours - work_package.derived_remaining_hours) \
          / work_package.derived_estimated_hours.to_f * 100
      end
    end

    # force done_ratio in status-based mode if given done_ratio is different from status default
    callback(:after_create) do |work_package, evaluator|
      next unless WorkPackage.status_based_mode?
      next unless evaluator.__override_names__.include?(:done_ratio)

      if work_package.read_attribute(:done_ratio) != evaluator.done_ratio
        work_package.update_column(:done_ratio, evaluator.done_ratio)
      end
    end
  end
end
