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

class Journable::WithHistoricAttributes
  class Loader
    def initialize(journables)
      @journables = Array(journables)
    end

    def journable_at_timestamp(journable, timestamp)
      at_timestamp(timestamp)[journable&.id]
    end

    def at_timestamp(timestamp)
      @at_timestamp ||= Hash.new do |h, t|
        h[t] = journalized_at_timestamp(t).index_by(&:id)
      end

      @at_timestamp[timestamp]
    end

    def first_category_id_of(category_ids)
      category_ids = category_ids.uniq
      return category_ids.first if category_ids.size <= 1

      cover_category_ids(category_ids)
      category_ids.select { @category_ranks.key?(it) }.min_by { @category_ranks[it] }
    end

    def work_package_ids_of_query_at_timestamp(query:, timestamp: nil)
      @work_package_ids_of_query_at_timestamp ||= Hash.new do |qh, q|
        qh[q] = Hash.new do |th, t|
          th[t] = work_package_ids_of_query_at_timestamp_calculation(q, t)
        end
      end

      @work_package_ids_of_query_at_timestamp[query][timestamp]
    end

    def load_journal_associations(journalized = journables)
      journal_ids = begin
        journalized.map(&:journal_id)
      rescue NoMethodError
        raise ArgumentError,
              "The provided journalized items do not have a journal_id included. " \
              "Please load them via any of the Journable::Timestamps#at_timestamp method. " \
              "ie: WorkPackage.at_timestamp(1.day.ago) or WorkPackage.find(1).at_timestamp(1.day.ago)"
      end

      load_custom_value_associations(journalized, journal_ids)
      load_versions_associations(journalized, journal_ids, kind: "target", association: :target_versions)
      load_versions_associations(journalized, journal_ids, kind: "observed_in", association: :observed_in_versions)
      load_labels_association(journalized, journal_ids)
      load_categories_association(journalized, journal_ids)

      journalized
    end

    private

    def load_custom_value_associations(journalized, journal_ids)
      customizable_journals_by_journal_id = load_customizable_journals_by_journal_id(journal_ids)

      journalized.each do |work_package|
        customizable_journals = Array(customizable_journals_by_journal_id[work_package.journal_id])
        set_custom_value_association_from_journal!(work_package:, customizable_journals:)
      end
    end

    def load_versions_associations(journalized, journal_ids, kind:, association:)
      return unless journalized_class.method_defined?(association)

      version_journals_by_journal_id = load_version_journals_by_journal_id(journal_ids, kind:)

      journalized.each do |work_package|
        version_journals = Array(version_journals_by_journal_id[work_package.journal_id])
        historic_versions = version_journals.filter_map(&:version).sort_by(&:id)
        set_association_from_journal!(work_package:, records: historic_versions, association:)
      end
    end

    def load_labels_association(journalized, journal_ids)
      return unless journalized_class.method_defined?(:labels)

      label_journals_by_journal_id = load_label_journals_by_journal_id(journal_ids)

      journalized.each do |work_package|
        label_journals = Array(label_journals_by_journal_id[work_package.journal_id])
        historic_labels = label_journals.filter_map(&:label).sort_by(&:id)
        set_association_from_journal!(work_package:, records: historic_labels, association: :labels)
      end
    end

    def load_categories_association(journalized, journal_ids)
      return unless journalized_class.method_defined?(:work_package_categories)

      category_journals_by_journal_id = load_category_journals_by_journal_id(journal_ids)

      historic_categories_by_work_package = journalized.index_with do |work_package|
        Array(category_journals_by_journal_id[work_package.journal_id]).filter_map(&:category).sort_by(&:id)
      end
      prime_category_ranks(historic_categories_by_work_package.values)

      historic_categories_by_work_package.each do |work_package, historic_categories|
        set_association_from_journal!(work_package:, records: historic_categories, association: :categories)
        set_category_id_from_categories!(work_package, historic_categories)
      end
    end

    def set_category_id_from_categories!(work_package, categories)
      work_package.category_id = first_category_id_of(categories.map(&:id))
      work_package.clear_attribute_changes([:category_id])
    end

    def prime_category_ranks(historic_category_sets)
      category_sets = historic_category_sets.map { |categories| categories.map(&:id) } + current_category_id_sets
      return if category_sets.none? { it.uniq.size > 1 }

      cover_category_ids(category_sets.flatten)
    end

    def current_category_id_sets
      current = journables.reject(&:historic?)
      ActiveRecord::Associations::Preloader.new(records: current, associations: :categories).call

      current.map { |work_package| work_package.categories.map(&:id) }
    end

    # Ids are ranked on demand, so a lookup never meets an id that was not ranked; deleted categories stay unranked.
    def cover_category_ids(category_ids)
      @covered_category_ids ||= Set.new
      uncovered = category_ids.to_set - @covered_category_ids
      return if uncovered.empty?

      @covered_category_ids.merge(uncovered)
      @category_ranks = Category.where(id: @covered_category_ids.to_a).alphabetical.pluck(:id).each_with_index.to_h
    end

    def work_package_ids_of_query_at_timestamp_calculation(query, timestamp)
      query = query.dup
      query.timestamps = [timestamp] if timestamp

      query.results.work_packages.where(id: journables.map(&:id)).pluck(:id)
    end

    def currently_visible_journables
      @currently_visible_journables ||= begin
        visible_ids = journalized_class.visible.where(id: journables.map(&:id)).pluck(:id)
        journables.select { |j| visible_ids.include?(j.id) }
      end
    end

    def currently_invisible_journables
      @currently_invisible_journables ||= journables - currently_visible_journables
    end

    def journalized_at_timestamp(tms)
      journalized = (currently_invisible_journalized_at_timestamp(tms) + currently_visible_journalized_at_timestamp(tms))
      load_journal_associations(journalized)
    end

    def currently_invisible_journalized_at_timestamp(timestamp)
      journalized_class.visible.at_timestamp(timestamp).where(id: currently_invisible_journables)
    end

    def currently_visible_journalized_at_timestamp(timestamp)
      journalized_class.at_timestamp(timestamp).where(id: currently_visible_journables)
    end

    def journalized_class
      journables.first.class
    end

    def load_customizable_journals_by_journal_id(journal_ids)
      Journal::CustomizableJournal
        .where(journal_id: journal_ids)
        .includes(:custom_field)
        .group_by(&:journal_id)
    end

    def load_version_journals_by_journal_id(journal_ids, kind:)
      Journal::WorkPackageVersionJournal
        .where(journal_id: journal_ids, kind:)
        .includes(:version)
        .group_by(&:journal_id)
    end

    def load_label_journals_by_journal_id(journal_ids)
      Journal::LabelJournal
        .where(journal_id: journal_ids)
        .includes(:label)
        .group_by(&:journal_id)
    end

    def load_category_journals_by_journal_id(journal_ids)
      Journal::WorkPackageCategoryJournal
        .where(journal_id: journal_ids)
        .includes(:category)
        .group_by(&:journal_id)
    end

    def set_custom_value_association_from_journal!(work_package:, customizable_journals:)
      # Build the associated customizable_journals as custom values, this way the historic work packages
      # will behave just as the normal ones. Additionally set the reverse customized association
      # on the custom_values that points to the work_package itself.
      historic_custom_values = customizable_journals.map do |customizable_journal|
        customizable_journal.as_custom_value(customized: work_package)
      end

      work_package.association(:custom_values).loaded!
      work_package.association(:custom_values).target = historic_custom_values
    end

    def set_association_from_journal!(work_package:, records:, association:)
      work_package.association(association).loaded!
      work_package.association(association).target = records
    end

    attr_accessor :journables
  end
  private_constant :Loader
end
