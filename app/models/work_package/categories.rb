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

module WorkPackage::Categories
  extend ActiveSupport::Concern

  included do
    has_many :work_package_categories, dependent: :delete_all
    has_many :categories, -> { order(:id) }, through: :work_package_categories, source: :category

    before_save :mirror_category_replacements_to_category_id
    after_save :persist_category_associations

    # nil leaves the categories untouched, [] removes all of them,
    # and a list of ids replaces the current set.
    attr_accessor :category_ids_replacements
  end

  class_methods do
    def update_categories_from_deletion(category, reassign_to: nil)
      return unless category.persisted?

      referencing_category(category).find_each do |work_package|
        replace_category(work_package, category, reassign_to)
      end
    end

    private

    def replace_category(work_package, category, reassign_to)
      remaining_ids = work_package.work_package_categories.pluck(:category_id) - [category.id]
      work_package.category_ids_replacements = remaining_ids | [reassign_to&.id].compact

      return if work_package.save(validate: false)

      Rails.logger.error "Failed to remove category from work package ##{work_package.id}: " \
                         "#{work_package.errors.full_messages.to_sentence}"
    end

    def referencing_category(category)
      # TODO: remove the single-value category_id branch on https://community.openproject.org/wp/FND-288
      where(id: WorkPackageCategory.where(category_id: category.id).select(:work_package_id))
        .or(where(category_id: category.id))
    end
  end

  def override_categories? = !category_ids_replacements.nil?

  def effective_categories
    return categories unless override_categories?

    Category.where(id: category_ids_replacements).order(:id).to_a
  end

  def effective_category
    candidates = effective_categories
    first_id = first_category_id_of(candidates.map(&:id))

    candidates.find { it.id == first_id }
  end

  def first_category_id_of(category_ids)
    category_ids = category_ids.uniq
    return category_ids.first if category_ids.size <= 1

    Category.where(id: category_ids).alphabetical.pick(:id)
  end

  private

  def mirror_category_replacements_to_category_id
    return unless override_categories?

    self.category_id = first_category_id_of(category_ids_replacements)
  end

  def persist_category_associations
    if override_categories?
      replace_categories(category_ids_replacements)
    elsif saved_change_to_category_id?
      replace_categories(Array(category_id))
    end

    self.category_ids_replacements = nil
  end

  def replace_categories(category_ids)
    work_package_categories.where.not(category_id: category_ids).delete_all
    work_package_categories.insert_all(category_ids.uniq.map { { category_id: it } }) if category_ids.any?

    work_package_categories.reset
    categories.reset
  end
end
