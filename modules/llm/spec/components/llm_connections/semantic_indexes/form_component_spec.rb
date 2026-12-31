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

require "rails_helper"
require_module_spec_helper

RSpec.describe LlmConnections::SemanticIndexes::FormComponent, type: :component do
  include Rails.application.routes.url_helpers

  include_context "with an embedding model offered"

  subject(:rendered_component) do
    with_request_url "/admin/semantic_search" do
      render_inline(described_class.new(semantic_index))
    end
  end

  context "for a new semantic index" do
    let(:semantic_index) { SemanticIndex.new }

    it "posts to the semantic indexes collection route" do
      rendered_component

      expect(page).to have_css("form[action='#{semantic_indexes_path}'][method='post']")
    end

    it "offers the automatic updates checkbox checked by default" do
      rendered_component

      expect(page).to have_checked_field(SemanticIndex.human_attribute_name(:automatic_updates))
    end

    it "offers the stored embedding models" do
      rendered_component

      autocompleter = page.find("[data-test-selector='llm-semantic-index--model']")
      expect(autocompleter[:"data-input-name"]).to include("semantic_index[llm_model_id]")
      expect(autocompleter[:"data-items"]).to include("bge-m3")
    end

    it "prefills the embedding batch size with its default" do
      rendered_component

      expect(page).to have_field(SemanticIndex.human_attribute_name(:batch_size), with: "100")
    end

    it "refreshes through the collection route" do
      rendered_component

      expect(page).to have_css("[data-controller='refresh-on-form-changes']" \
                               "[data-refresh-on-form-changes-turbo-stream-url-value='#{refresh_form_semantic_indexes_path}']")
      expect(page).to have_css("form[data-refresh-on-form-changes-target='form']")
    end
  end

  context "with a model chosen" do
    let(:semantic_index) { SemanticIndex.new(llm_model: provider.models.find_by!(external_id: "bge-m3")) }

    def dimensions_field = page.find_field(SemanticIndex.human_attribute_name(:embedding_vector_dimensions))

    it "leaves the dimensions to the administrator for a model that supports custom dimensions" do
      rendered_component

      expect(dimensions_field[:readonly]).to be_nil
      expect(page).to have_text(I18n.t("admin.semantic_indexes.form.dimensions_custom_caption"))
    end

    it "fixes the dimensions for a model that does not" do
      provider.capability_verdicts.find_by!(model_id: "bge-m3", capability: "custom_dimensions")
                .update!(state: "unsupported")

      rendered_component

      expect(dimensions_field[:readonly]).to be_present
      expect(page).to have_text(I18n.t("admin.semantic_indexes.form.dimensions_fixed_caption"))
    end

    it "limits the dimensions to what can be stored" do
      rendered_component

      expect(dimensions_field[:max]).to eq(WorkPackageEmbedding::DIMENSIONS.to_s)
    end

    it "says when the support could not be checked" do
      provider.capability_verdicts.find_by!(model_id: "bge-m3", capability: "custom_dimensions")
                .update!(state: "unknown")

      rendered_component

      expect(page).to have_text(I18n.t("admin.semantic_indexes.form.dimensions_unknown_caption"))
    end

    it "marks a model whose vectors are too large to store" do
      provider.capability_verdicts.find_by!(model_id: "bge-m3", capability: "custom_dimensions")
                .update!(state: "unsupported")
      provider.capability_verdicts.find_by!(model_id: "bge-m3", capability: "embeddings")
                .update!(detail: { "dimensions" => WorkPackageEmbedding::DIMENSIONS + 96 })

      rendered_component

      expect(page.find("[data-test-selector='llm-semantic-index--model']")[:"data-items"])
        .to include("bge-m3 (vectors too large)")
    end
  end

  context "for a persisted semantic index" do
    let(:semantic_index) { create(:semantic_index, title: "Qwen3 baseline", model_identifier: "bge-m3") }

    it "patches the semantic index's own route" do
      rendered_component

      expect(page).to have_css("form[action='#{semantic_index_path(semantic_index)}']")
      expect(page).to have_css("input[name='_method'][value='patch']", visible: :all)
    end

    it "keeps the model choosable" do
      rendered_component

      autocompleter = page.find("[data-test-selector='llm-semantic-index--model']")
      expect(autocompleter[:"data-disabled"]).to eq("false")
      expect(autocompleter[:"data-items"]).to include("bge-m3")
    end

    it "keeps the embedding batch size editable" do
      rendered_component

      expect(page).to have_field(SemanticIndex.human_attribute_name(:batch_size),
                                 with: semantic_index.batch_size.to_s, disabled: false)
    end

    it "does not offer the automatic updates checkbox on edit" do
      rendered_component

      expect(page).to have_no_field(SemanticIndex.human_attribute_name(:automatic_updates))
    end
  end

  context "when the parameters are locked" do
    let(:semantic_index) { create(:semantic_index) }

    it "warns to only use a compatible model" do
      rendered_component

      expect(page).to have_text(I18n.t("admin.semantic_indexes.form.fixed_parameters"))
    end

    it "renders the numbers disabled" do
      rendered_component

      expect(page).to have_field(SemanticIndex.human_attribute_name(:context_token_length), disabled: true)
      expect(page).to have_field(SemanticIndex.human_attribute_name(:embedding_vector_dimensions), disabled: true)
    end

    it "refreshes for another provider but not for another model, because there is nothing to fill in" do
      rendered_component

      expect(page.find("[data-test-selector='llm-semantic-index--provider']")[:"data-hidden-field-action"])
        .to include("refresh-on-form-changes#triggerTurboStream")
      expect(page.find("[data-test-selector='llm-semantic-index--model']")[:"data-hidden-field-action"]).to be_nil
    end
  end

  context "when it is being indexed" do
    let(:semantic_index) { create(:semantic_index, :indexing) }

    it "says that the model can't be changed either" do
      rendered_component

      expect(page).to have_text(I18n.t("admin.semantic_indexes.form.locked_while_indexing"))

      autocompleter = page.find("[data-test-selector='llm-semantic-index--model']")
      expect(autocompleter[:"data-disabled"]).to eq("true")
      expect(page.find("[data-test-selector='llm-semantic-index--provider']")[:"data-disabled"]).to eq("true")
    end
  end

  context "with a validation error on the title" do
    let(:semantic_index) { build(:semantic_index, title: "Qwen3 baseline") }

    before { semantic_index.errors.add(:title, :blank) }

    it "still posts to the semantic indexes collection route" do
      rendered_component

      expect(page).to have_css("form[action='#{semantic_indexes_path}'][method='post']")
    end

    it "renders the error message next to the field" do
      rendered_component

      expect(page).to have_text(semantic_index.errors.full_messages_for(:title).first)
    end
  end

  context "with an error on the semantic index as a whole" do
    let(:semantic_index) { build(:semantic_index) }

    before { semantic_index.errors.add(:base, :limit_reached, count: 5) }

    it "renders the error message above the form" do
      rendered_component

      expect(page).to have_css(".Banner", text: "At most 5 semantic indexes can exist.")
    end
  end
end
