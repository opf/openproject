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

#
require "spec_helper"

RSpec.describe Primer::OpenProject::Forms::RichTextArea, type: :forms do
  include ViewComponent::TestHelpers

  let(:params) { { rich_text_options: {} } }
  let(:model) { build_stubbed(:comment) }

  def render_form
    render_in_view_context(model, namespace, params) do |model, namespace, params|
      primer_form_with(url: "/foo", model:, namespace:) do |f|
        render_inline_form(f) do |test_form|
          test_form.rich_text_area(name: :ultimate_answer, label: "Ultimate answer", **params)
        end
      end
    end
  end

  subject(:rendered_form) do
    render_form
    page
  end

  shared_examples_for "successful render" do |text_area_id:|
    it "renders the label" do
      expect(rendered_form).to have_element :label, for: text_area_id
    end

    it "renders the hidden textarea" do
      expect(rendered_form).to have_field text_area_id, type: "textarea", visible: :hidden
    end

    it "renders the rich text area" do
      expect(rendered_form).to have_element "opce-ckeditor-augmented-textarea",
                                            "text-area-id": text_area_id
    end
  end

  context "without form namespace" do
    let(:namespace) { nil }

    context "with default field id" do
      it_behaves_like "successful render", text_area_id: "comment_ultimate_answer"
    end

    context "without prefixing model name" do
      let(:params) { { scope_id_to_model: false, rich_text_options: {} } }

      it "renders the label" do
        expect(rendered_form).to have_element :label, for: "ultimate_answer"
      end

      it "renders the hidden textarea" do
        expect(rendered_form).to have_field "ultimate_answer", type: "textarea", visible: :hidden
      end

      it "renders the rich text area" do
        expect(rendered_form).to have_element "opce-ckeditor-augmented-textarea",
                                              "text-area-id": "ultimate_answer"
      end
    end

    context "with explicit field id" do
      let(:params) { { id: "explicit_id", rich_text_options: {} } }

      it_behaves_like "successful render", text_area_id: "explicit_id"
    end
  end

  context "with form namespace" do
    let(:namespace) { "super_form" }

    context "with default field id" do
      it_behaves_like "successful render", text_area_id: "super_form_comment_ultimate_answer"
    end

    context "without prefixing model name" do
      let(:params) { { scope_id_to_model: false, rich_text_options: {} } }

      it "renders the label" do
        expect(rendered_form).to have_element :label, for: "super_form_ultimate_answer"
      end

      it "renders the hidden textarea" do
        expect(rendered_form).to have_field "super_form_ultimate_answer", type: "textarea", visible: :hidden
      end

      it "renders the rich text area" do
        expect(rendered_form).to have_element "opce-ckeditor-augmented-textarea",
                                              "text-area-id": "super_form_ultimate_answer"
      end
    end

    context "with explicit field id" do
      let(:params) { { id: "explicit_id", rich_text_options: {} } }

      it_behaves_like "successful render", text_area_id: "super_form_explicit_id"
    end
  end

  context "with editor options" do
    let(:namespace) { nil }
    let(:resource) { { _links: { attachments: { href: "/api/v3/things/1/attachments" } } } }
    let(:params) do
      {
        rich_text_options: {
          editorType: "constrained",
          "macros" => "wiki",
          storage_key: "thing-1",
          previewContext: "/api/v3/projects/1",
          showAttachments: false,
          primerized: true,
          additionalToolbarItems: %w[horizontalLine],
          resource:,
          with_text_formatting: true,
          footer: "Footer text",
          data: { "custom-field-id": 3 }
        }
      }
    end

    it "renders the editor inputs as plain attributes" do
      expect(rendered_form).to have_element "opce-ckeditor-augmented-textarea" do |element|
        expect(element["editor-type"]).to eq("constrained")
        expect(element["macros"]).to eq("wiki")
        expect(element["storage-key"]).to eq("thing-1")
        expect(element["preview-context"]).to eq("/api/v3/projects/1")
        expect(element["show-attachments"]).to eq("false")
        expect(element["primerized"]).to eq("")
        expect(element["turbo-mode"]).to eq("")
        expect(element["additional-toolbar-items"]).to eq('["horizontalLine"]')
        expect(element["resource"]).to be_json_eql(resource.to_json)
        expect(element["data-custom-field-id"]).to eq("3")
        expect(element["data-test-selector"]).to eq("augmented-text-area-ultimate_answer")
      end
    end

    it "keeps non-input options off the element" do
      expect(rendered_form).to have_element "opce-ckeditor-augmented-textarea" do |element|
        expect(element.native.attributes.keys).not_to include("with-text-formatting", "footer", "data-footer")
      end
      expect(rendered_form).to have_text "Footer text"
    end
  end

  context "with turbo mode disabled and a symbol macros option" do
    let(:namespace) { nil }
    let(:params) { { rich_text_options: { turboMode: false, macros: :none } } }

    it "renders both as string attributes" do
      expect(rendered_form).to have_element "opce-ckeditor-augmented-textarea" do |element|
        expect(element["turbo-mode"]).to eq("false")
        expect(element["macros"]).to eq("none")
      end
    end
  end

  context "without editor options" do
    let(:namespace) { nil }

    it "turns macros off and omits the resource" do
      expect(rendered_form).to have_element "opce-ckeditor-augmented-textarea" do |element|
        expect(element["macros"]).to eq("false")
        expect(element["resource"]).to be_nil
      end
    end
  end
end
