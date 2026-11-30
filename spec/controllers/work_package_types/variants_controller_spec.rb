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

RSpec.describe WorkPackageTypes::VariantsController do
  shared_let(:admin) { create(:admin) }

  let(:type) { create(:type) }

  before { login_as user }

  context "with admin access" do
    let(:user) { admin }

    describe "GET index" do
      let!(:variant) { create(:type_variant, type:, variant_name: "Hardware") }

      before { get :index, params: { type_id: type.id } }

      render_views

      it "renders the tab, listing the type's named variants" do
        expect(response).to have_http_status(:ok)
        expect(response).to render_template(:index)
        expect(response.body).to include("Hardware")
      end
    end

    describe "GET index as a turbo frame request" do
      let!(:variant) { create(:type_variant, type:, variant_name: "Hardware") }
      let!(:other_variant) { create(:type_variant, type:, variant_name: "Software") }

      render_views

      before do
        request.headers["Turbo-Frame"] = WorkPackageTypes::VariantsListComponent::FRAME_ID

        get :index, params: { type_id: type.id, query: "hard" }
      end

      it "renders the filtered list on its own, without the surrounding page" do
        expect(response).to have_http_status(:ok)
        expect(response).not_to render_template(:index)
        expect(response.body).to include("Hardware")
        expect(response.body).not_to include("Software")
      end
    end

    describe "POST make_default" do
      context "for the base variant" do
        let(:variant) { type.default_variant }

        before { post :make_default, params: { type_id: type.id, id: variant.id }, format: :turbo_stream }

        it "marks it as the one new projects start with and morphs the list" do
          expect(response).to have_http_status(:ok)
          expect(response.body).to include(WorkPackageTypes::Types::GroupedListComponent.component_id)
          expect(response.body).to include(I18n.t("types.index.enabled_in_new_projects"))
          expect(variant.reload).to be_enabled_in_new_projects
        end
      end

      context "for a named variant" do
        let!(:variant) { create(:type_variant, type:) }

        before { post :make_default, params: { type_id: type.id, id: variant.id }, format: :turbo_stream }

        it "marks it too: either variant of a type can be the one new projects start with" do
          expect(response).to have_http_status(:ok)
          expect(response.body).to include(WorkPackageTypes::Types::GroupedListComponent.component_id)
          expect(response.body).to include(variant.variant_name).and include(I18n.t("types.index.enabled_in_new_projects"))
          expect(variant.reload).to be_enabled_in_new_projects
        end
      end

      context "for a variant of another type" do
        let(:other_variant) { create(:type).default_variant }

        before { post :make_default, params: { type_id: type.id, id: other_variant.id } }

        it "does not find it, so the flag stays put" do
          expect(response).to have_http_status(:not_found)
          expect(other_variant.reload).not_to be_enabled_in_new_projects
        end
      end
    end

    describe "POST remove_default" do
      let(:type) { create(:type, default_variant_enabled_in_all_projects: true) }
      let(:variant) { type.default_variant }

      before { post :remove_default, params: { type_id: type.id, id: variant.id }, format: :turbo_stream }

      it "clears the flag and morphs the list" do
        expect(response).to have_http_status(:ok)
        expect(response.body).to include(WorkPackageTypes::Types::GroupedListComponent.component_id)
        expect(response.body).not_to include(I18n.t("types.index.enabled_in_new_projects"))
        expect(variant.reload).not_to be_enabled_in_new_projects
      end
    end

    describe "DELETE destroy" do
      let(:type) { create(:type, name: "Reportable") }
      let!(:variant) { create(:type_variant, type:, variant_name: "Doomed") }
      let!(:survivor) { create(:type_variant, type:, variant_name: "Survivor") }

      before { delete :destroy, params: { type_id: type.id, id: variant.id }, format: :turbo_stream }

      it "deletes it and morphs the admin types list in place" do
        expect(response).to have_http_status(:ok)
        expect(response.body).to include(WorkPackageTypes::Types::GroupedListComponent.component_id)
        expect(response.body).to include("Reportable").and include("Survivor")
        expect(response.body).not_to include("Doomed")
        expect(TypeVariant).not_to exist(id: variant.id)
      end
    end

    describe "morphing the list the action was triggered from" do
      let!(:variant) { create(:type_variant, type:) }
      let(:variants_tab) { WorkPackageTypes::VariantsListComponent::LIST_CONTEXT }

      it "morphs the variants tab list after make_default" do
        post :make_default, params: { type_id: type.id, id: variant.id, list_context: variants_tab },
                            format: :turbo_stream

        expect(response.body).to include(WorkPackageTypes::VariantsListComponent.component_id)
        expect(response.body).to include(variant.variant_name).and include(I18n.t("types.index.enabled_in_new_projects"))
      end

      it "morphs the variants tab list after remove_default" do
        variant.update!(enabled_in_new_projects: true)

        post :remove_default, params: { type_id: type.id, id: variant.id, list_context: variants_tab },
                              format: :turbo_stream

        expect(response.body).to include(WorkPackageTypes::VariantsListComponent.component_id)
        expect(response.body).to include(variant.variant_name)
        expect(response.body).not_to include(I18n.t("types.index.enabled_in_new_projects"))
      end

      it "morphs the variants tab list in place on destroy" do
        survivor = create(:type_variant, type:, variant_name: "Survivor")

        delete :destroy, params: { type_id: type.id, id: variant.id, list_context: variants_tab },
                         format: :turbo_stream

        expect(response.body).to include(WorkPackageTypes::VariantsListComponent.component_id)
        expect(response.body).to include(survivor.variant_name)
        expect(response.body).not_to include(variant.variant_name)
      end
    end

    describe "POST convert_to_global" do
      let!(:variant) { create(:project_owned_type_variant, type:, project: create(:project), variant_name: "Hardware") }

      it "detaches it from its project and falls back to the types index" do
        post :convert_to_global, params: { type_id: type.id, id: variant.id }

        expect(response).to redirect_to(types_path)
        expect(variant.reload.project_id).to be_nil
      end

      context "when a global sibling already carries the name" do
        before { create(:type_variant, type:, variant_name: "Hardware") }

        it "opens the rename dialog and leaves it project-owned" do
          post :convert_to_global, params: { type_id: type.id, id: variant.id }, format: :turbo_stream

          expect(response.body).to include(WorkPackageTypes::Types::ConvertToGlobalRenameDialogComponent::DIALOG_ID)
          expect(variant.reload).to be_project_owned
        end

        it "renames and detaches it when a free name is supplied" do
          post :convert_to_global,
               params: { type_id: type.id, id: variant.id, type_variant: { variant_name: "Firmware" } }

          expect(response).to redirect_to(types_path)
          expect(variant.reload).to have_attributes(variant_name: "Firmware", project_id: nil)
        end

        it "repaints the rename form when the supplied name is taken too" do
          post :convert_to_global,
               params: { type_id: type.id, id: variant.id, type_variant: { variant_name: "Hardware" } },
               format: :turbo_stream

          expect(response).to have_http_status(:unprocessable_content)
          expect(variant.reload).to be_project_owned
        end
      end

      context "for a variant of another type" do
        let(:other_variant) { create(:project_owned_type_variant, project: create(:project)) }

        it "does not find it, so nothing is converted" do
          post :convert_to_global, params: { type_id: type.id, id: other_variant.id }

          expect(response).to have_http_status(:not_found)
          expect(other_variant.reload).to be_project_owned
        end
      end
    end

    describe "GET convert_to_global_dialog" do
      let!(:variant) { create(:project_owned_type_variant, type:, project: create(:project), variant_name: "Hardware") }

      it "opens the confirmation dialog when the variant can be converted as-is" do
        get :convert_to_global_dialog, params: { type_id: type.id, id: variant.id }, format: :turbo_stream

        expect(response.body).to include(WorkPackageTypes::Types::ConvertToGlobalDialogComponent::DIALOG_ID)
      end

      context "when a global sibling already carries the name" do
        before { create(:type_variant, type:, variant_name: "Hardware") }

        it "still opens the confirmation dialog, deferring the name clash to the conversion" do
          get :convert_to_global_dialog, params: { type_id: type.id, id: variant.id }, format: :turbo_stream

          expect(response.body).to include(WorkPackageTypes::Types::ConvertToGlobalDialogComponent::DIALOG_ID)
        end
      end

    end

    describe "morphing the admin list while a filter is active" do
      let(:type) { create(:type, name: "Reportable") }
      let!(:doomed) { create(:type_variant, type:, variant_name: "Doomed") }

      it "carries the query filter so a non-matching sibling stays hidden after a destroy morph" do
        create(:type_variant, type:, variant_name: "Hardware")
        create(:type_variant, type:, variant_name: "Software")

        delete :destroy, params: { type_id: type.id, id: doomed.id, query: "hard" }, format: :turbo_stream

        expect(response.body).to include(WorkPackageTypes::Types::GroupedListComponent.component_id)
        expect(response.body).to include("Hardware")
        expect(response.body).not_to include("Software")
      end

      it "carries the migrated filter so a non-migrated sibling stays hidden after a destroy morph" do
        create(:type_variant, type:, variant_name: "From migration", created_by_migration: true)
        create(:type_variant, type:, variant_name: "Hand made")

        delete :destroy, params: { type_id: type.id, id: doomed.id,
                                   created_by_migration: WorkPackageTypes::MigrationFilterComponent::MIGRATED },
                         format: :turbo_stream

        expect(response.body).to include(WorkPackageTypes::Types::GroupedListComponent.component_id)
        expect(response.body).to include("From migration")
        expect(response.body).not_to include("Hand made")
      end
    end

    describe "morphing the admin list after a destroy empties the last page",
             with_settings: { per_page_options: "1" } do
      let!(:first_type) { create(:type, name: "First") }
      let!(:last_type) { create(:type, name: "Last") }
      let!(:kept) { create(:type_variant, type: first_type, variant_name: "Kept migrated", created_by_migration: true) }
      let!(:doomed) { create(:type_variant, type: last_type, variant_name: "Doomed migrated", created_by_migration: true) }

      it "repaints the last remaining page" do
        delete :destroy, params: { type_id: last_type.id, id: doomed.id, page: 2,
                                   created_by_migration: WorkPackageTypes::MigrationFilterComponent::MIGRATED },
                         format: :turbo_stream

        expect(response.body).to include(WorkPackageTypes::Types::GroupedListComponent.component_id)
        expect(response.body).to include("Kept migrated")
      end
    end
  end

  context "without admin access" do
    let(:user) { create(:user) }
    let(:variant) { type.default_variant }

    describe "POST make_default" do
      before { post :make_default, params: { type_id: type.id, id: variant.id } }

      it "is forbidden and leaves the flag untouched" do
        expect(response).to have_http_status(:forbidden)
        expect(variant.reload).not_to be_enabled_in_new_projects
      end
    end

    describe "GET convert_to_global_dialog" do
      let(:variant) { create(:project_owned_type_variant, type:, project: create(:project)) }

      before { get :convert_to_global_dialog, params: { type_id: type.id, id: variant.id } }

      it "is forbidden" do
        expect(response).to have_http_status(:forbidden)
      end
    end

    describe "POST convert_to_global" do
      let(:variant) { create(:project_owned_type_variant, type:, project: create(:project)) }

      before { post :convert_to_global, params: { type_id: type.id, id: variant.id } }

      it "is forbidden and leaves the variant project-owned" do
        expect(response).to have_http_status(:forbidden)
        expect(variant.reload).to be_project_owned
      end
    end
  end
end
