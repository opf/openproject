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

format_cases = {
  WorkPackageCustomField => %w[list weighted_item_list string],
  TimeEntryCustomField => %w[text date float user version string bool list int],
  VersionCustomField => %w[text date float int user bool string list version],
  GroupCustomField => %w[text date float int bool list string],
  ProjectCustomField => %w[
    text date link calculated_value float weighted_item_list user bool int string list version
  ],
  UserCustomField => %w[text date float int list string bool]
}.freeze

RSpec.describe CustomFields::DetailsForm, type: :forms do
  include_context "with rendered form"

  let(:field_rules) do
    {
      custom_field_section_id: ->(model) { model.is_a?(ProjectCustomField) || model.is_a?(UserCustomField) },
      has_comment: ->(model) { model.is_a?(ProjectCustomField) },
      is_filter: ->(model) { model.is_a?(WorkPackageCustomField) },
      project_specific_value_restriction: lambda { |model|
        model.is_a?(WorkPackageCustomField) && %w[list weighted_item_list].include?(model.field_format)
      },
      allow_additional_project_values: lambda { |model|
        model.is_a?(WorkPackageCustomField) && %w[list weighted_item_list].include?(model.field_format)
      },
      project_level_value_management: lambda { |model|
        model.is_a?(WorkPackageCustomField) && %w[list weighted_item_list].include?(model.field_format)
      },
      content_right_to_left: ->(model) { model.is_a?(WorkPackageCustomField) && model.field_format == "text" },
      user_self_editable: ->(model) { model.is_a?(UserCustomField) },
      visible_on_user_card: ->(model) { model.is_a?(UserCustomField) },
      is_for_all: ->(model) { model.is_a?(ProjectCustomField) },
      searchable: lambda { |model|
        (model.is_a?(WorkPackageCustomField) || model.is_a?(ProjectCustomField)) &&
          %w[string text link list].include?(model.field_format)
      },
      admin_only: ->(model) { model.is_a?(ProjectCustomField) || model.is_a?(UserCustomField) },
      min_length: ->(model) { %w[string text].include?(model.field_format) },
      max_length: ->(model) { %w[string text].include?(model.field_format) },
      min_value: ->(model) { %w[int float].include?(model.field_format) },
      max_value: ->(model) { %w[int float].include?(model.field_format) },
      regexp: ->(model) { %w[string int float text link].include?(model.field_format) },
      default_value: ->(model) { %w[string int float text link bool].include?(model.field_format) },
      multi_value: ->(model) do
        %w[list user version].include?(model.field_format) ||
          (model.is_a?(ProjectCustomField) && model.field_format == "weighted_item_list")
      end,
      is_required: ->(model) { %w[calculated_value bool].exclude?(model.field_format) },
      formula: ->(model) { model.field_format == "calculated_value" },
      allow_non_open_versions: ->(model) { model.field_format == "version" }
    }
  end

  let(:form_arguments) { { url: "/foo", model:, scope: :custom_field } }
  let(:model) { model_class.new(field_format:, formula: "2 + 2") }

  prepend_before do
    create(:project_custom_field_section) if model_class == ProjectCustomField
    create(:user_custom_field_section) if model_class == UserCustomField
  end

  def field_label(field)
    case field
    when :custom_field_section_id
      I18n.t("activerecord.attributes.project_custom_field.custom_field_section")
    when :formula
      I18n.t(:label_formula)
    when :project_specific_value_restriction
      I18n.t("custom_fields.project_specific_values.allow.label")
    else
      I18n.t("activerecord.attributes.custom_field.#{field}")
    end
  end

  def expect_labeled_control(field)
    label = field_label(field)
    name = "custom_field[#{field}]"

    if field == :formula
      expect(page).to have_selector(:pattern_input, label)
      expect(page).to have_css("input[type='hidden'][name='#{name}']", visible: :all)
    elsif field == :default_value && field_format == "text"
      expect(page).to have_selector(:rich_text_field, label)
      expect(page).to have_field(label, type: "textarea", name:, visible: :all)
    elsif field == :project_specific_value_restriction
      expect(page).to have_field(label, type: "radio", name:, disabled: :all)
    elsif %i[allow_additional_project_values project_level_value_management].include?(field)
      expect(page).to have_field(label, type: "checkbox", name:, disabled: :all, visible: :all)
    else
      expect(page).to have_field(label, type: control_type(field), name:)
    end
  end

  def control_type(field)
    case field
    when :custom_field_section_id then "select"
    when :min_length, :max_length, :min_value, :max_value then "number"
    when :regexp then "text"
    when :default_value then field_format == "bool" ? "checkbox" : "text"
    when :project_specific_value_restriction then "radio"
    else "checkbox"
    end
  end

  format_cases.each do |custom_field_class, formats|
    formats.each do |format|
      context "with a #{custom_field_class.name} in #{format} format" do
        let(:model_class) { custom_field_class }
        let(:field_format) { format }

        it "renders labeled controls of the correct type for the format", :aggregate_failures do
          expect(page).to have_field(I18n.t(:label_name), type: "text", name: "custom_field[name]")
          field_rules.each do |field, visible|
            selector = "[name='custom_field[#{field}]']"

            if visible.call(model)
              expect_labeled_control(field)
            else
              expect(page).to have_no_css(selector, visible: :all)
              expect(page).to have_no_selector(:label, field_label(field))
            end
          end
        end
      end
    end
  end

  context "with a WorkPackageCustomField with project-specific values" do
    let(:model_class) { WorkPackageCustomField }
    let(:field_format) { "list" }
    let(:model) { model_class.new(field_format:, project_specific_value_restriction: "allow") }

    it "selects manually choosing the values for each project" do
      expect(page).to have_checked_field(I18n.t("custom_fields.project_specific_values.allow.label"), with: "allow")
      expect(page).to have_unchecked_field(I18n.t("custom_fields.project_specific_values.all.label"))
    end

    context "when the enterprise plan does not include project-specific values" do
      it "keeps the selection usable and offers the upsell" do
        expect(page).to have_field(I18n.t("custom_fields.project_specific_values.allow.label"), disabled: false)
        expect(page).to have_text(I18n.t("ee.upsell.project_specific_list_values.description"))
      end
    end
  end

  context "with a WorkPackageCustomField with deactivated values per project" do
    let(:model_class) { WorkPackageCustomField }
    let(:field_format) { "list" }
    let(:model) { model_class.new(field_format:, project_specific_value_restriction: "block") }

    it "selects manually deactivating the values for each project" do
      expect(page).to have_checked_field(I18n.t("custom_fields.project_specific_values.block.label"), with: "block")
      expect(page).to have_unchecked_field(I18n.t("custom_fields.project_specific_values.allow.label"), disabled: :all)
    end
  end

  context "with a WorkPackageCustomField without project-specific values" do
    let(:model_class) { WorkPackageCustomField }
    let(:field_format) { "list" }

    context "when the enterprise plan includes project-specific values", with_ee: %i[project_specific_list_values] do
      it "offers to choose the values for each project" do
        expect(page).to have_field(I18n.t("custom_fields.project_specific_values.allow.label"), disabled: false)
        expect(page).to have_field(I18n.t("custom_fields.project_specific_values.block.label"), disabled: false)
        expect(page).to have_no_text(I18n.t("ee.upsell.project_specific_list_values.description"))
      end
    end

    context "when the enterprise plan does not include project-specific values" do
      it "does not offer to choose the values for each project and offers the upsell" do
        expect(page).to have_field(I18n.t("custom_fields.project_specific_values.allow.label"), disabled: true)
        expect(page).to have_field(I18n.t("custom_fields.project_specific_values.block.label"), disabled: true)
        expect(page).to have_text(I18n.t("ee.upsell.project_specific_list_values.description"))
      end
    end
  end

  describe "project admin settings" do
    let(:model_class) { WorkPackageCustomField }
    let(:field_format) { "list" }
    let(:project_specific_value_restriction) { nil }
    let(:allow_additional_project_values) { false }
    let(:project_level_value_management) { false }
    let(:model) do
      model_class.new(field_format:,
                      project_specific_value_restriction:,
                      allow_additional_project_values:,
                      project_level_value_management:)
    end

    context "when all values are available in all projects", with_ee: %i[project_specific_list_values] do
      it "only offers adding project-specific values below the selected mode", :aggregate_failures do
        expect(page).to have_unchecked_field("custom_field_allow_additional_project_values_all")
        expect(page).to have_no_field("custom_field_project_level_value_management_all", visible: :all)

        expect(page).to have_field("custom_field_allow_additional_project_values_allow", visible: :hidden, disabled: true)
        expect(page).to have_field("custom_field_project_level_value_management_allow", visible: :hidden, disabled: true)
        expect(page).to have_field("custom_field_allow_additional_project_values_block", visible: :hidden, disabled: true)
        expect(page).to have_field("custom_field_project_level_value_management_block", visible: :hidden, disabled: true)
      end
    end

    context "when allowing values per project", with_ee: %i[project_specific_list_values] do
      let(:project_specific_value_restriction) { "allow" }
      let(:project_level_value_management) { true }

      it "offers both settings below the selected mode", :aggregate_failures do
        expect(page).to have_checked_field("custom_field_project_level_value_management_allow")
        expect(page).to have_unchecked_field("custom_field_allow_additional_project_values_allow")

        expect(page).to have_field("custom_field_allow_additional_project_values_all", visible: :hidden, disabled: true)
        expect(page).to have_field("custom_field_project_level_value_management_block", visible: :hidden, disabled: true)
      end
    end

    context "when blocking values per project and project admins can add values",
            with_ee: %i[project_specific_list_values] do
      let(:project_specific_value_restriction) { "block" }
      let(:allow_additional_project_values) { true }

      it "offers both settings below the selected mode", :aggregate_failures do
        expect(page).to have_unchecked_field("custom_field_project_level_value_management_block")
        expect(page).to have_checked_field("custom_field_allow_additional_project_values_block")
      end
    end

    context "when the enterprise plan does not include project-specific values" do
      let(:project_specific_value_restriction) { "allow" }

      it "disables the settings below the selected mode", :aggregate_failures do
        expect(page).to have_field("custom_field_project_level_value_management_allow", disabled: true)
        expect(page).to have_field("custom_field_allow_additional_project_values_allow", disabled: true)
      end
    end

    context "with values projects have added", with_ee: %i[project_specific_list_values] do
      let(:model) do
        create(:list_wp_custom_field, :project_specific_blocklist, possible_values: %w[A], allow_additional_project_values:)
          .tap do |custom_field|
            project = create(:project)
            create(:hierarchy_item, parent: custom_field.hierarchy_root, label: "Own", project:)
            create(:hierarchy_item, parent: custom_field.hierarchy_root, label: "Other", project:)
            create(:hierarchy_item, parent: custom_field.hierarchy_root, label: "Foreign", project: create(:project))
          end
      end

      it "warns that the values remain while project admins can no longer add values" do
        expect(page).to have_css("[data-test-selector='remaining-project-values-warning']",
                                 text: "2 projects already have 3 project-specific values.",
                                 count: 1)
      end

      it "shows the warning while project admins may not add values" do
        expect(page).to have_css("[data-show-when-checked-target='effect'][data-show-when='unchecked']" \
                                 "[data-target-name='allow_additional_project_values_block']",
                                 visible: :visible)
        expect(page).to have_field("custom_field_allow_additional_project_values_block") do |field|
          field["data-show-when-checked-target"] == "cause" &&
            field["data-target-name"] == "allow_additional_project_values_block"
        end
      end

      context "when project admins can add values" do
        let(:allow_additional_project_values) { true }

        it "renders the warning hidden, to show it once adding values is disabled" do
          expect(page).to have_no_css("[data-test-selector='remaining-project-values-warning']")
          expect(page).to have_css("[data-test-selector='remaining-project-values-warning']", visible: :hidden)
        end
      end
    end
  end
end
