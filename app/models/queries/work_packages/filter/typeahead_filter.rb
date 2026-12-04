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

class Queries::WorkPackages::Filter::TypeaheadFilter <
  Queries::WorkPackages::Filter::WorkPackageFilter
  def type
    :search
  end

  def joins
    %i[type status]
  end

  # Whether every word of the term is one the typeahead resolves by keyword rather
  # than by content: an ID, a semantic identifier, a status category, or a word of a
  # status or type name. Semantic search adds nothing but noise for such terms.
  def self.keyword_query?(term)
    words = term.to_s.downcase.split
    words.any? && words.all? { |word| keyword?(word) }
  end

  def self.keyword?(word)
    candidate = word.delete_prefix("#")

    candidate.match?(/\A\d+\z/) ||
      candidate.match?(/\A#{WorkPackage::SemanticIdentifier::SEMANTIC_ID_PATTERN.source}\z/i) ||
      keyword_name_words.include?(word)
  end
  private_class_method :keyword?

  def self.keyword_name_words
    RequestStore.fetch(:typeahead_keyword_name_words) do
      category_labels = %w[to_do in_progress closed].map { |category| Status.human_attribute_name("category.#{category}") }
      names = category_labels + Status.pluck(:name) + Type.pluck(:name)

      names.flat_map { |name| name.downcase.split }.to_set
    end
  end
  private_class_method :keyword_name_words

  def where
    parts = values.map(&:split).flatten

    parts.map { |part| "(#{conditions_for(part).join(' OR ')})" }.join(" AND ")
  end

  def conditions_for(part) # rubocop:disable Metrics/AbcSize
    conditions = [subject_condition(part),
                  project_name_condition(part),
                  type_name_condition(part),
                  status_name_condition(part),
                  status_category_condition(part)]

    if (match = part.match(/\A(#)?(#{Projects::Identifier::SEMANTIC_FORMAT.source}-?\d*)\z/i))
      conditions << work_package_identifier_condition(hash_prefixed: match[1].present?, search_term: match[2])
    end

    if (match = part.match(/\A(#)?(\d+)\z/))
      conditions << id_or_sequence_number_condition(hash_prefixed: match[1].present?, search_term: match[2])
    end

    conditions.compact
  end

  def subject_condition(string)
    "#{WorkPackage.table_name}.id IN (SELECT id FROM #{WorkPackage.table_name} " \
      "WHERE #{Queries::Operators::Contains.sql_for_field([string], WorkPackage.table_name, 'subject')})"
  end

  def project_name_condition(string)
    Queries::Operators::Contains.sql_for_field([string], Project.table_name, "name")
  end

  def type_name_condition(string)
    Queries::Operators::Contains.sql_for_field([string], Type.table_name, "name")
  end

  def status_name_condition(string)
    Queries::Operators::Contains.sql_for_field([string], Status.table_name, "name")
  end

  def status_category_condition(string)
    search_term = string.downcase

    if Status.human_attribute_name("category.to_do").downcase.include?(search_term)
      "#{Status.table_name}.category = 'to_do'"
    elsif Status.human_attribute_name("category.in_progress").downcase.include?(search_term)
      "#{Status.table_name}.category = 'in_progress'"
    elsif Status.human_attribute_name("category.closed").downcase.include?(search_term)
      "#{Status.table_name}.category = 'closed'"
    end
  end

  def work_package_identifier_condition(hash_prefixed:, search_term:)
    return unless Setting::WorkPackageIdentifier.semantic? || hash_prefixed

    alias_condition = Queries::Operators::StartsWith.sql_for_field(
      [search_term], WorkPackageSemanticAlias.table_name, "identifier"
    )
    "#{WorkPackage.table_name}.id IN " \
      "(SELECT work_package_id FROM #{WorkPackageSemanticAlias.table_name} WHERE #{alias_condition})"
  end

  def id_or_sequence_number_condition(hash_prefixed:, search_term:)
    if Setting::WorkPackageIdentifier.classic? || hash_prefixed
      id_condition(search_term)
    else
      sequence_number_condition(search_term)
    end
  end

  def id_condition(string)
    "#{WorkPackage.table_name}.id::varchar(20) LIKE '%#{string}%'"
  end

  def sequence_number_condition(string)
    "#{WorkPackage.table_name}.id IN " \
      "(SELECT id FROM #{WorkPackage.table_name} WHERE sequence_number = #{string})"
  end
end
