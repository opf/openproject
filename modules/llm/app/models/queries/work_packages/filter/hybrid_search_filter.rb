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

# When the semantic search returns nothing (e.g. it timed out), this degrades to the plain
# text search filter, ordered by most recently updated.
class Queries::WorkPackages::Filter::HybridSearchFilter <
  Queries::WorkPackages::Filter::WorkPackageFilter
  include Queries::WorkPackages::Filter::SemanticSearchMixin

  RRF_K = 60
  TEXT_RANKING_LIMIT = 1000

  def type
    :search
  end

  def human_name
    I18n.t("label_search_hybrid")
  end

  def where
    return "1=0" if search_term.blank?

    "(#{text_where}) OR (#{semantic_where})"
  end

  def search_term
    values.first
  end

  def query_vector
    Llm::WorkPackages::SemanticSearch.query_vector(search_term)
  end

  def ranked_work_package_ids
    @ranked_work_package_ids ||= begin
      semantic_ids = semantic_work_package_ids
      semantic_ids.empty? ? [] : reciprocal_rank_fusion(text_work_package_ids, semantic_ids)
    end
  end

  private

  def text_where
    text_filter.where
  end

  def text_work_package_ids
    WorkPackage
      .where(id: candidate_work_packages.select(:id))
      .where(text_where)
      .order(updated_at: :desc, id: :desc)
      .limit(TEXT_RANKING_LIMIT)
      .pluck(:id)
  end

  def reciprocal_rank_fusion(*rankings)
    scores = Hash.new(0.0)
    rankings.each do |ids|
      ids.each.with_index(1) { |id, rank| scores[id] += 1.0 / (RRF_K + rank) }
    end

    scores.sort_by.with_index { |(_id, score), index| [-score, index] }.map(&:first)
  end

  def text_filter
    @text_filter ||= ::Queries::WorkPackages::Filter::SearchFilter.create!(
      name: :search, context:, operator: "**", values: [search_term]
    )
  end
end
