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

require "spec_helper"

RSpec.describe AI::SubjectSuggestions::Generate, with_flag: { ai_text_actions: true } do
  shared_let(:type) { create(:type, name: "Bug") }
  shared_let(:criteria) { create(:text_wp_custom_field, name: "Acceptance criteria", types: [type]) }
  shared_let(:notes) { create(:text_wp_custom_field, name: "Notes", types: [type]) }
  shared_let(:version) { create(:string_wp_custom_field, name: "Found in", types: [type]) }
  shared_let(:other_type_field) { create(:text_wp_custom_field, name: "Elsewhere") }
  shared_let(:project) { create(:project, types: [type]) }
  shared_let(:work_package) do
    create(:work_package, project:, type:, description: "Login fails in **Safari**.",
                          custom_values: { criteria.id => "User can log in.", version.id => "1.2" })
  end

  let(:gateway) { AI::TextTransforms::FakeGateway.new(deltas: ["\"Fix login in Safari\"\n\nBecause it fails."]) }
  let(:context) { AI::TextTransforms::Context.for_work_package(work_package) }
  let(:form_values) { {} }

  subject(:call) { described_class.new(context:, form_values:, gateway:).call }

  it "sends the fixed prompt with the type, description and filled long text fields and returns a plain subject" do
    expect(call.result).to eq("Fix login in Safari")
    expect(gateway.calls.sole[:system]).to include(*described_class.seeded_prompt.strip.split("\n\n", 2), "LANGUAGE")
    expect(gateway.calls.sole[:user]).to eq(<<~TEXT.strip)
      Type: Bug

      Description:
      Login fails in **Safari**.

      Acceptance criteria:
      User can log in.
    TEXT
  end

  it "gives the model one deadline for all its attempts" do
    described_class.new(context:, form_values:, gateway:, clock: -> { 1000.0 }).call

    expect(gateway.calls.sole).to include(timeout: described_class::TIMEOUT, deadline: 1000.0 + described_class::TIMEOUT)
  end

  context "for a saved work package with values edited in the form" do
    let(:form_values) { { description: "Edited in the form.", custom_fields: { notes.id.to_s => "Unsaved note." } } }

    it "sends the form values instead of the stored ones" do
      call

      expect(gateway.calls.sole[:user]).to eq(<<~TEXT.strip)
        Type: Bug

        Description:
        Edited in the form.

        Notes:
        Unsaved note.
      TEXT
    end
  end

  context "for a new work package" do
    let(:context) { AI::TextTransforms::Context.for_new_work_package(project:, type:) }
    let(:form_values) do
      {
        description: "Typed in the form.",
        custom_fields: {
          criteria.id.to_s => "Criteria from the form.",
          version.id.to_s => "1.2",
          other_type_field.id.to_s => "Not on this type."
        }
      }
    end

    it "sends only the long text fields of the type" do
      call

      expect(gateway.calls.sole[:user]).to eq(<<~TEXT.strip)
        Type: Bug

        Description:
        Typed in the form.

        Acceptance criteria:
        Criteria from the form.
      TEXT
    end
  end

  {
    "no text to base a subject on" => [{ description: "  " }, "ai.subject_suggestion.errors.no_content"],
    "more text than the text assistant accepts" =>
      [{ description: "a" * AI::TextTransformRun::MAX_INPUT_LENGTH }, "ai.subject_suggestion.errors.too_long"]
  }.each do |situation, (values, message)|
    context "with #{situation}" do
      let(:form_values) { values }

      it "fails without asking the model" do
        expect(call.message).to eq(I18n.t(message))
        expect(gateway.calls).to be_empty
      end
    end
  end

  context "when the model answers with nothing usable" do
    let(:gateway) { AI::TextTransforms::FakeGateway.new(deltas: ["```\n```"]) }

    it "fails" do
      expect(call).to be_failure
      expect(call.message).to eq(I18n.t("ai.text_transform.errors.upstream_error"))
    end
  end
end
