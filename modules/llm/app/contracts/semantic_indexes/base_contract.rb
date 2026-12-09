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

module SemanticIndexes
  class BaseContract < ::ModelContract
    include RequiresAdminGuard

    attribute :title
    attribute :description
    attribute :batch_size
    attribute :llm_model_id
    attribute :automatic_updates
    attribute :embedding_vector_dimensions, writable: -> { model.new_record? }
    attribute :context_token_length, writable: -> { model.new_record? }
    attribute :send_dimensions, writable: -> { model.new_record? }

    validate :model_offered, if: -> { model.llm_model_id.present? && model.llm_model_id_changed? }
    validate :custom_dimensions_support_known, if: -> { model.llm_model.present? && model.new_record? }

    private

    def custom_dimensions_support_known
      case model.llm_model.custom_dimensions_state
      when nil
        errors.add(:llm_model_id, :custom_dimensions_unknown)
      when "unsupported"
        own_dimensions_storable
      end
    end

    def own_dimensions_storable
      size = model.llm_model.dimensions

      if size.nil?
        errors.add(:llm_model_id, :dimensions_unknown)
      elsif size > WorkPackageEmbedding::DIMENSIONS
        errors.add(:llm_model_id, :dimensions_too_large, size:, maximum: WorkPackageEmbedding::DIMENSIONS)
      end
    end

    def model_offered
      return if model.llm_model&.offers_embeddings?

      errors.add(:llm_model_id, :not_offered)
    end
  end
end
