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

# A model an inference provider can address.
#
# Rows come from two places: discovered from the server's model list, or entered
# by an administrator. Both are addressed by +external_id+, which is whatever the
# deployment calls the model -- provider-specific and not comparable across
# vendors, which is why it is never used as a lookup key into a public catalogue.
class LlmModel < ApplicationRecord
  # The connection columns that reference a model row, cleared when it goes.
  CONNECTION_DEFAULTS = %i[default_chat_model_id default_embedding_model_id].freeze

  # Bounded because the value is a btree index entry and comes from whatever the
  # remote server chose to call its models.
  MAX_EXTERNAL_ID_LENGTH = 512

  belongs_to :inference_provider, optional: false
  has_many :feature_bindings, class_name: "LlmFeatureBinding", dependent: :restrict_with_error
  has_many :semantic_indexes, dependent: :restrict_with_error

  validates :external_id,
            presence: true,
            length: { maximum: MAX_EXTERNAL_ID_LENGTH },
            uniqueness: { scope: :inference_provider_id }

  validates :embedding_vector_dimensions,
            numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: WorkPackageEmbedding::DIMENSIONS },
            allow_nil: true

  scope :active, -> { where(active: true) }
  scope :discovered, -> { where(manual: false) }
  scope :manual, -> { where(manual: true) }
  scope :by_identifier, -> { order(:external_id) }

  # display_name is an administrator's; the name the server or the registry
  # reported is metadata, so a refresh updates one and never the other.
  def name = display_name.presence || raw_metadata["name"].presence || external_id

  def name_with_provider = "#{name} @ #{inference_provider.title}"

  def in_use? = uses.any?

  def uses
    indexes = semantic_indexes.pluck(:title).map { |title| I18n.t("admin.llm_models.uses.semantic_index", title:) }
    features = feature_bindings.map { |binding| binding.feature&.label || binding.feature_key }
    defaults = connection_defaults.map { |attribute| LlmConnection.human_attribute_name(attribute) }

    indexes + features + defaults
  end

  def connection_defaults
    connection = LlmConnection.current

    CONNECTION_DEFAULTS.select { |attribute| connection.public_send(attribute) == id }
  end

  # Precedence: what an administrator set, then what the server reported (vLLM
  # and SGLang publish the operator's actual --max-model-len), then what a
  # registry believes about the model in general.
  def context_window
    raw_metadata["admin_context_window"] ||
      raw_metadata["max_model_len"] ||
      raw_metadata["context_window"]
  end

  def admin_context_window = raw_metadata["admin_context_window"]

  # Written into raw_metadata rather than a column, so the validation has to read
  # back what the setter wrote. Without it "abc" became 0 and "-5" stayed -5,
  # both present enough for context_window_source to call them an administrator's
  # and mask the figure the server reported.
  validates :admin_context_window,
            numericality: { only_integer: true, greater_than: 0 },
            allow_nil: true

  def context_window_source
    return :admin if raw_metadata["admin_context_window"].present?
    return :server if raw_metadata["max_model_len"].present?
    return :registry if raw_metadata["context_window"].present?

    nil
  end

  # Stored as given when it is not a number at all, so the validation has
  # something to reject rather than silently turning "abc" into 0.
  def admin_context_window=(value)
    self.raw_metadata = if value.blank?
                          raw_metadata.except("admin_context_window")
                        else
                          raw_metadata.merge("admin_context_window" => Integer(value, exception: false) || value)
                        end
  end

  def dimensions(verdict = verdict_for(:embeddings))
    embedding_vector_dimensions || verdict&.dimensions
  end

  def custom_dimensions_state
    verdict_for(:custom_dimensions)&.state.presence_in(%w[supported unsupported])
  end

  # Capability assertions are stored as verdicts, not columns. These virtual
  # attributes let the edit form treat them as ordinary fields, so the whole
  # screen can be a single Primer form rather than hand-written inputs.
  (Llm::Capabilities::CHAT + Llm::Capabilities::EMBEDDING_PARAMETERS).each do |capability|
    define_method(:"capability_#{capability}") do
      capability_overrides.fetch(capability.to_s) { admin_capability_state(capability) }
    end

    define_method(:"capability_#{capability}=") do |value|
      capability_overrides[capability.to_s] = value.presence
    end
  end

  def capability_overrides = @capability_overrides ||= {}

  # Only an administrator's own assertion is shown as the field's value. A
  # verdict from a probe or a registry is displayed alongside instead, so that
  # saving the form does not silently adopt it as the administrator's.
  def admin_capability_state(capability)
    verdict_for(capability)&.then { |verdict| verdict.source_admin? ? verdict.state : nil }
  end

  # A model is an embedding model when its embeddings verdict says so, and a
  # chat model otherwise. There is no third kind, and no model is both.
  def embedding? = verdict_for(:embeddings)&.state == "supported"

  def offers_embeddings? = active? && embedding?

  # A model being added has no type until an administrator picks one, so the
  # form offers no preselected type to submit as if it had been chosen.
  def model_type
    return @model_type if @model_type || new_record?

    embedding? ? :embedding : :chat
  end

  def model_type=(value)
    @model_type = value.presence&.to_sym
  end

  def capability_verdicts = inference_provider.capability_verdicts.for_model(external_id)

  def verdict_for(capability)
    capability_verdicts.for_capability(capability).first
  end

  # Discovered models the server stopped offering are switched off rather than
  # deleted, so a binding or verdict pointing at one still has something to
  # name. Manual entries are never switched off by a refresh: nothing confirms
  # them, so nothing can un-confirm them either.
  def withdrawn? = !active? && !manual?
end
