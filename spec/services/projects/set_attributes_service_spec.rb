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

RSpec.describe Projects::SetAttributesService, type: :model do
  let(:user) { build_stubbed(:user) }
  let(:contract_class) do
    contract = class_double(Projects::CreateContract)

    allow(contract)
      .to receive(:new)
      .with(project, user, options: contract_options)
      .and_return(contract_instance)

    contract
  end
  let(:contract_instance) do
    instance_double(Projects::CreateContract, validate: contract_valid, errors: contract_errors)
  end
  let(:contract_valid) { true }
  let(:contract_errors) do
    instance_double(ActiveModel::Errors)
  end
  let(:project_valid) { true }
  let(:contract_options) { {} }
  let(:instance) do
    described_class.new(user:,
                        model: project,
                        contract_class:,
                        contract_options:)
  end
  let(:call_attributes) { {} }
  let(:project) do
    build_stubbed(:project)
  end

  describe "call" do
    before do
      allow(project)
        .to receive(:valid?)
        .and_return(project_valid)

      allow(contract_instance)
        .to receive(:validate)
        .and_return(contract_valid)
    end

    subject { instance.call(call_attributes) }

    it "is successful" do
      expect(subject).to be_success
    end

    it "calls validation" do
      subject

      expect(contract_instance)
        .to have_received(:validate)
    end

    it "sets the attributes" do
      subject

      expect(project.attributes.slice(*project.changed).symbolize_keys)
        .to eql call_attributes
    end

    it "does not persist the project" do
      allow(project)
        .to receive(:save)

      subject

      expect(project)
        .not_to have_received(:save)
    end

    shared_examples "setting status attributes" do
      let(:status_explanation) { "A magic dwells in each beginning." }

      it "sets the project status code" do
        expect(subject.result.status_code)
          .to eq status_code
      end

      it "sets the project status explanation" do
        expect(subject.result.status_explanation)
          .to eq status_explanation
      end
    end

    context "for a new record" do
      let(:project) do
        Project.new
      end

      describe "identifier default value" do
        context "with an identifier provided" do
          let(:call_attributes) do
            {
              identifier: "lorem"
            }
          end

          it "does not alter the identifier" do
            expect(subject.result.identifier)
              .to eql "lorem"
          end
        end
      end

      describe "public default value", with_settings: { default_projects_public: true } do
        context "with a value for is_public provided" do
          let(:call_attributes) do
            {
              public: false
            }
          end

          it "does not alter the public value" do
            expect(subject.result)
              .not_to be_public
          end
        end

        context "with no value for public provided" do
          it "sets uses the default value" do
            expect(subject.result)
              .to be_public
          end
        end
      end

      describe "wiki default value" do
        context "when enabling wikis by default", with_settings: { default_projects_wiki: true } do
          it "enables the wiki" do
            expect(subject.result.wiki).to be_enabled
          end

          context "and when the project already has a disabled wiki" do
            before do
              project.build_wiki(enabled: false)
            end

            it "keeps the wiki disabled" do
              expect(subject.result.wiki).not_to be_enabled
            end
          end
        end

        context "when disabling wikis by default", with_settings: { default_projects_wiki: false } do
          it "creates the wiki, but disabled" do
            expect(subject.result.wiki).not_to be_enabled
          end

          context "and when the project already has an enabled wiki" do
            before do
              project.build_wiki(enabled: true)
            end

            it "keeps the wiki enabled" do
              expect(subject.result.wiki).to be_enabled
            end
          end
        end
      end

      describe "enabled_module_names default value", with_settings: { default_projects_modules: ["news", "forums"] } do
        context "with a value for enabled_module_names provided" do
          let(:call_attributes) do
            {
              enabled_module_names: %w(activity costs)
            }
          end

          it "does not alter the enabled modules" do
            expect(subject.result.enabled_module_names)
              .to match_array %w(activity costs)
          end
        end

        context "with no value for enabled_module_names provided" do
          it "sets a default enabled modules" do
            expect(subject.result.enabled_module_names)
              .to match_array %w(news forums)
          end
        end

        context "with the enabled modules being set before" do
          before do
            project.enabled_module_names = %w(activity costs)
          end

          it "does not alter the enabled modules" do
            expect(subject.result.enabled_module_names)
              .to match_array %w(activity costs)
          end
        end
      end

      describe "enabled_module_names dependencies" do
        context "with a provided module depending on others" do
          let(:call_attributes) do
            {
              enabled_module_names: %w(backlogs)
            }
          end

          it "appends the dependencies" do
            expect(subject.result.enabled_module_names)
              .to contain_exactly("backlogs", "board_view", "work_package_tracking")
          end
        end

        context "with the dependencies already provided" do
          let(:call_attributes) do
            {
              enabled_module_names: %w(backlogs board_view work_package_tracking)
            }
          end

          it "does not duplicate them" do
            expect(subject.result.enabled_module_names)
              .to contain_exactly("backlogs", "board_view", "work_package_tracking")
          end
        end

        context "with a provided module whose dependency is not available" do
          let(:call_attributes) do
            {
              enabled_module_names: %w(backlogs activity)
            }
          end

          before do
            allow(OpenProject::AccessControl).to receive(:disabled_project_modules).and_return(%i[board_view])
          end

          it "drops the module that is not available" do
            expect(subject.result.enabled_module_names)
              .to contain_exactly("activity")
          end
        end

        context "with default modules whose dependency is not available",
                with_settings: { default_projects_modules: %w[backlogs activity] } do
          before do
            allow(OpenProject::AccessControl).to receive(:disabled_project_modules).and_return(%i[board_view])
          end

          it "drops the module that is not available" do
            expect(subject.result.enabled_module_names)
              .to contain_exactly("activity")
          end
        end

        context "with the default modules depending on others",
                with_settings: { default_projects_modules: ["backlogs"] } do
          it "appends the dependencies" do
            expect(subject.result.enabled_module_names)
              .to contain_exactly("backlogs", "board_view", "work_package_tracking")
          end
        end
      end

      describe "types default value" do
        # Persisted rather than stubbed: the service resolves what new projects start with by
        # querying TypeVariant.enabled_in_new_projects, so the flag has to be in the database.
        let!(:default_types) do
          [create(:type, default_variant_enabled_in_all_projects: true)]
        end

        context "with a value for project_types provided" do
          let(:other_types) { [create(:type)] }
          let(:call_attributes) do
            {
              project_types: other_types.map { |type| ProjectType.new(type:) }
            }
          end

          it "does not alter the types" do
            expect(subject.result.project_types.map(&:type))
              .to match_array other_types
          end
        end

        context "with no value for types provided" do
          it "sets the default types" do
            expect(subject.result.project_types.map(&:type_id))
              .to match_array default_types.map(&:id)
          end

          it "leaves each row on the type's base variant" do
            project_types = subject.result.project_types
            # ProjectType names the base variant on validation, which the service does not run.
            project_types.each(&:validate)

            expect(project_types.map(&:variant_id))
              .to match_array(default_types.map { |type| type.default_variant.id })
          end
        end

        context "with the types being set before" do
          let(:types) { [build(:type, name: "lorem")] }

          before do
            project.association(:project_types).target = types.map { |type| ProjectType.new(type:) }
            project.association(:project_types).loaded!
          end

          it "does not alter the types modules" do
            expect(subject.result.project_types.map { |pt| pt.type.name })
              .to match_array %w(lorem)
          end
        end
      end

      describe "work package attachments default value" do
        context "if global setting is set to show work package attachments",
                with_settings: { show_work_package_attachments: true } do
          it "does not deactivate work package attachments" do
            expect(subject.result.deactivate_work_package_attachments).to be_falsey
          end
        end

        context "if global setting is set to hide work package attachments",
                with_settings: { show_work_package_attachments: false } do
          it "deactivates work package attachments" do
            expect(subject.result.deactivate_work_package_attachments).to be_truthy
          end
        end
      end

      describe "internal comments default value" do
        context "when the instance default is enabled", with_settings: { default_projects_internal_comments: true } do
          it "enables internal comments" do
            expect(subject.result.enabled_internal_comments).to be true
          end

          context "when internal comments are explicitly disabled" do
            let(:call_attributes) { { enabled_internal_comments: false } }

            it "keeps internal comments disabled" do
              expect(subject.result.enabled_internal_comments).to be false
            end
          end

          context "when settings are provided without internal comments" do
            let(:call_attributes) { { settings: {} } }

            it "leaves internal comments unset" do
              expect(subject.result.enabled_internal_comments).to be_nil
            end
          end
        end

        context "when the instance default is disabled", with_settings: { default_projects_internal_comments: false } do
          it "disables internal comments" do
            expect(subject.result.enabled_internal_comments).to be false
          end
        end
      end

      describe "project status" do
        context "with valid status attributes" do
          let(:status_code) { "on_track" }
          let(:call_attributes) do
            {
              status_code:,
              status_explanation:
            }
          end

          include_examples "setting status attributes"
        end

        context "with an invalid status code provided" do
          let(:status_code) { "wrong" }
          let(:call_attributes) do
            {
              status_code:,
              status_explanation:
            }
          end

          include_examples "setting status attributes"
        end
      end
    end

    context "for an existing project" do
      describe "project status" do
        let(:project) do
          build_stubbed(:project, :with_status)
        end

        context "with a value provided" do
          let(:status_code) { "at_risk" }
          let(:status_explanation) { "Still some magic there." }
          let(:call_attributes) do
            {
              status_code:,
              status_explanation:
            }
          end

          include_examples "setting status attributes"
        end
      end
    end

    context "with a required custom field" do
      shared_let(:required_custom_field) { create(:text_project_custom_field, is_required: true) }
      shared_let(:call_attributes) { { custom_field_values: { required_custom_field.id => "Provided value" } } }

      context "when skip_custom_field_validation is true" do
        let(:contract_options) { { skip_custom_field_validation: true } }
        let(:project) { create(:project) }

        it "deactivates custom field validations" do
          allow(project).to receive(:deactivate_custom_field_validations!).and_call_original
          subject

          expect(project).to have_received(:deactivate_custom_field_validations!)
        end

        it "clears the custom values to validate" do
          subject

          expect(subject.result.custom_values_to_validate).to be_empty
        end
      end

      context "when skip_custom_field_validation is false" do
        let(:contract_options) { { skip_custom_field_validation: false } }
        let(:project) { create(:project) }

        it "does not deactivate custom field validations" do
          allow(project).to receive(:deactivate_custom_field_validations!).and_call_original
          subject

          expect(project).not_to have_received(:deactivate_custom_field_validations!)
        end

        it "keeps the custom values to validate" do
          custom_field_ids = subject.result.custom_values_to_validate.map(&:custom_field_id).uniq

          expect(custom_field_ids).to contain_exactly(required_custom_field.id)
        end
      end
    end
  end
end
