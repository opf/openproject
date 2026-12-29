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

RSpec.describe LlmConnections::InferenceProviders::TableComponent, type: :component do
  let(:rows) { [] }

  subject(:rendered_component) do
    with_request_url "/admin/llm_connection" do
      render_inline(described_class.new(rows:, activity: Llm::ProviderActivity.new(rows)))
    end
  end

  context "without a provider" do
    it "asks for the first provider" do
      rendered_component

      expect(page).to have_css("h2", text: "No provider setup")
      expect(page).to have_text("Please add an inference provider to start using its LLM features.")
    end

    it "leads to the page that adds one, with a name that contains the visible text" do
      rendered_component

      button = page.find("[data-test-selector='llm-inference-provider--blank-new-button']")
      expect(button[:href]).to eq("/admin/inference_providers/new")
      expect(button).to have_text("Provider")
      expect(button["aria-label"]).to eq("Add provider")
    end
  end

  context "with a provider" do
    let(:rows) { [create(:inference_provider, title: "Stored")] }

    it "lists it and shows no blank slate" do
      rendered_component

      expect(page).to have_text("Stored")
      expect(page).to have_no_text("No provider setup")
      expect(page).to have_no_test_selector("llm-inference-provider--blank-new-button")
    end
  end
end
