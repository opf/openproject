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

class SemanticIndex < ApplicationRecord
  MAX_BATCH_SIZE = 1000
  SLOTS = (1..5)

  belongs_to :llm_model
  has_many :llm_feature_bindings, dependent: :nullify

  scope :with_automatic_updates, -> { where(automatic_updates: true) }

  validates :title, presence: true
  validates :llm_model_id, presence: true
  validates :embedding_vector_dimensions,
            numericality: { only_integer: true, greater_than: 0,
                            less_than_or_equal_to: WorkPackageEmbedding::DIMENSIONS }
  validates :context_token_length, numericality: { only_integer: true, greater_than: 0 }
  validates :batch_size,
            numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_BATCH_SIZE }
  validates :slot, inclusion: { in: SLOTS }, uniqueness: true, allow_nil: true
  validate :slot_assigned

  def self.free_slot = (SLOTS.to_a - pluck(:slot)).first

  def self.limit_reached? = free_slot.nil?

  def self.semantic_search_binding
    semantic_search_bindings.first_or_initialize
  end

  def self.semantic_search_bindings
    LlmConnection.current.feature_bindings.where(feature_key: "semantic_search")
  end

  def self.active
    joins(:llm_feature_bindings).merge(semantic_search_bindings).first
  end

  def self.active_id
    semantic_search_bindings.pick(:semantic_index_id)
  end

  def active? = persisted? && self.class.active_id == id

  def status
    return "indexing" if indexing?
    return "ready" if searchable?
    return "failed" if error_message.present?

    "not_indexed"
  end

  def indexing_batch
    return if indexing_batch_id.nil?

    GoodJob::BatchRecord.find_by(id: indexing_batch_id)
  end

  def prefill_from_model(previous:)
    self.context_token_length = prefilled(context_token_length, llm_model&.context_window,
                                          previous&.context_window)
    self.embedding_vector_dimensions = prefilled(embedding_vector_dimensions,
                                                 prefillable_dimensions(llm_model),
                                                 prefillable_dimensions(previous))
    adopt_custom_dimensions_support if llm_model
  end

  def adopt_custom_dimensions_support
    self.send_dimensions = llm_model.custom_dimensions_state != "unsupported"
    self.embedding_vector_dimensions = llm_model.dimensions unless send_dimensions?
  end

  def requested_dimensions
    embedding_vector_dimensions if send_dimensions? && embedding_vector_dimensions != llm_model.dimensions
  end

  def indexing? = index_job_pending? || indexing_batch_running?

  def indexing_batch_running?
    indexing_batch_id.present? && GoodJob::Job.exists?(batch_id: indexing_batch_id, finished_at: nil)
  end

  def prerequisite_error
    reason =
      if !LlmConnection.available?
        :no_connection
      elsif !llm_model&.offers_embeddings?
        :model_missing
      end
    return if reason.nil?

    I18n.t(reason, scope: "admin.semantic_indexes.indexing.not_ready", model: llm_model&.external_id)
  end

  def searchable?
    OpenProject::Llm::Pgvector.available? &&
      WorkPackageEmbedding.for_semantic_index(self).where.not(embedding: nil).exists?
  end

  def index_jobs = GoodJob::Job.where(concurrency_key: Llm::IndexWorkPackagesJob.concurrency_key(id))

  private

  def prefillable_dimensions(model)
    dimensions = model&.dimensions
    return dimensions if dimensions.nil? || model.custom_dimensions_state == "unsupported"

    [dimensions, WorkPackageEmbedding::DIMENSIONS].min
  end

  def prefilled(current, from_model, from_previous_model)
    current.blank? || current == from_previous_model.to_i ? from_model : current
  end

  def index_job_pending? = index_jobs.exists?(finished_at: nil)

  def slot_assigned
    errors.add(:base, :limit_reached, count: SLOTS.size) if slot.nil?
  end
end
