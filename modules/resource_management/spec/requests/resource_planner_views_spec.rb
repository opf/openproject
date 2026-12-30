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

RSpec.describe "ResourcePlannerViews requests",
               :skip_csrf, type: :rails_request, with_ee: %i[resource_management] do
  shared_let(:project) { create(:project, enabled_module_names: %w[resource_management work_package_tracking]) }
  shared_let(:user) do
    create(:user, member_with_permissions: { project => %i[view_resource_planners view_work_packages] })
  end

  let(:resource_planner) { create(:resource_planner, project:, principal: user) }
  let(:view) do
    ResourceWorkPackageList.create!(name: "Original", parent: resource_planner, project:, principal: user)
  end

  before { login_as user }

  describe "GET show" do
    it "renders the view's work package list" do
      get project_resource_planner_view_path(project, resource_planner, view)

      expect(response).to have_http_status(:ok)
    end

    # Regression: the planner's own show page renders the same template and
    # must build the list content as well.
    it "renders the planner's show page with its default view" do
      view

      get project_resource_planner_path(project, resource_planner)

      expect(response).to have_http_status(:ok)
    end

    it "renders the planner's show page when it has no views yet" do
      get project_resource_planner_path(project, resource_planner)

      expect(response).to have_http_status(:ok)
    end
  end

  describe "GET show with an automatic list larger than a page" do
    let(:query) do
      Query.new_default(project:, user:).tap do |q|
        q.name = "List"
        q.save!
      end
    end
    let(:paginated_view) do
      ResourceWorkPackageList.create!(name: "Automatic", parent: resource_planner, project:, principal: user, query:)
    end

    let!(:work_packages) { create_list(:work_package, 2, project:) }

    before { allow(Setting).to receive(:per_page_options_array).and_return([1, 100]) }

    def subjects_on(**query_params)
      get project_resource_planner_view_path(project, resource_planner, paginated_view, **query_params)
      work_packages.map(&:subject).select { |subject| response.body.include?(subject) }
    end

    it "renders the pagination controls and splits the work packages across pages" do
      first_page = subjects_on(per_page: 1)
      expect(response.body).to include("op-pagination--pages")
      expect(first_page.size).to eq(1)

      second_page = subjects_on(per_page: 1, page: 2)
      expect(second_page.size).to eq(1)

      expect(first_page + second_page).to match_array(work_packages.map(&:subject))
    end
  end

  describe "GET show for a manually-picked list" do
    let(:query) do
      Query.new_default(project:, user:).tap do |q|
        q.name = "List"
        q.add_filter("manual_sort", "ow", [])
        q.sort_criteria = [%w[manual_sorting asc]]
        q.save!
      end
    end
    let(:manual_view) do
      ResourceWorkPackageList.create!(name: "Hand-picked", parent: resource_planner, project:, principal: user, query:)
    end

    let!(:work_packages) { create_list(:work_package, 2, project:) }

    before do
      allow(Setting).to receive(:per_page_options_array).and_return([1, 100])
      work_packages.each_with_index { |wp, i| query.ordered_work_packages.create!(work_package: wp, position: i + 1) }
    end

    it "stays unpaginated so drag-and-drop keeps the full list" do
      get project_resource_planner_view_path(project, resource_planner, manual_view, per_page: 1)

      expect(response.body).not_to include("op-pagination--pages")
      work_packages.each { |wp| expect(response.body).to include(wp.subject) }
    end
  end

  describe "POST create" do
    subject(:perform) do
      post project_resource_planner_views_path(project, resource_planner),
           params: {
             view_class_name: "ResourceWorkPackageList",
             # `filter_mode` is submitted scoped to the `view` form, exactly as
             # the configure form renders it.
             view: { name: "Work packages", filter_mode: "automatic" },
             filters: [{ status_id: { operator: "o", values: [] } }].to_json
           },
           as: :turbo_stream
    end

    it "persists the view together with a query carrying the submitted filters" do
      expect { perform }.to change(ResourceWorkPackageList, :count).by(1)

      view = ResourceWorkPackageList.last
      expect(view.name).to eq("Work packages")
      expect(view.category).to eq("resource_management")
      expect(view.query).to be_a(Query)
      expect(view.query.name).to eq(I18n.t("resource_management.work_package_list.query_name", name: "Work packages"))
      expect(view.query.filters.map(&:name)).to contain_exactly(:status_id)
    end

    it "stores the query without subprojects", with_settings: { display_subprojects_work_packages: true } do
      perform

      expect(Query.find(ResourceWorkPackageList.last.query_id).include_subprojects).to be(false)
    end

    context "when the view is manually hand-picked" do
      subject(:perform) do
        post project_resource_planner_views_path(project, resource_planner),
             params: {
               view_class_name: "ResourceWorkPackageList",
               view: { name: "Hand-picked", filter_mode: "manual" },
               # The hidden filter form still serializes its (ignored) default state.
               filters: [{ status_id: { operator: "o", values: [] } }].to_json
             },
             as: :turbo_stream
      end

      it "sets up the query for manual sorting instead of applying the filters" do
        perform

        query = ResourceWorkPackageList.last.query
        expect(query).to be_manually_sorted
        expect(query.filters.map(&:name)).to contain_exactly(:manual_sort)
      end

      it "stores the query without subprojects", with_settings: { display_subprojects_work_packages: true } do
        perform

        expect(Query.find(ResourceWorkPackageList.last.query_id).include_subprojects).to be(false)
      end

      it "opens the edit dialog pre-selected on manual rather than automatic" do
        perform
        view = ResourceWorkPackageList.last

        get edit_project_resource_planner_view_path(project, resource_planner, view), as: :turbo_stream

        manual_radio = response.body[/<input[^>]*value="manual"[^>]*>/]
        expect(manual_radio).to include("checked")
      end
    end
  end

  describe "GET new (configure step)" do
    it "pre-fills the view name with the view type's label" do
      get new_project_resource_planner_view_path(project, resource_planner),
          params: { view_class_name: "ResourceWorkPackageList" },
          as: :turbo_stream

      expect(response).to have_http_status(:ok)
      name_field = response.body[/<input[^>]*name="view\[name\]"[^>]*>/]
      expect(name_field).to include(%(value="#{I18n.t('resource_management.view_types.resource_work_package_list.label')}"))
    end
  end

  describe "PATCH update" do
    subject(:perform) do
      patch project_resource_planner_view_path(project, resource_planner, view),
            params: { view: { name: "Renamed view" } },
            as: :turbo_stream
    end

    it "persists the new name" do
      perform

      expect(response).to have_http_status(:ok)
      expect(view.reload.name).to eq("Renamed view")
    end

    it "switches an automatic view to manual via the view-scoped filter_mode" do
      patch project_resource_planner_view_path(project, resource_planner, view),
            params: {
              view: { name: "Original", filter_mode: "manual" },
              filters: [{ status_id: { operator: "o", values: [] } }].to_json
            },
            as: :turbo_stream

      query = view.reload.query
      expect(query.filters.map(&:name)).to contain_exactly(:manual_sort)
      expect(query).to be_manually_sorted
    end

    context "when the stored query still includes subprojects" do
      let(:view) do
        ResourceWorkPackageList.create!(name: "Original", parent: resource_planner, project:, principal: user).tap do |v|
          v.update!(query: v.build_default_query.tap do |q|
            q.name = "Original"
            q.include_subprojects = true
          end)
        end
      end

      it "stores it without subprojects once the filters are saved" do
        patch project_resource_planner_view_path(project, resource_planner, view),
              params: {
                view: { name: "Original", filter_mode: "automatic" },
                filters: [{ status_id: { operator: "o", values: [] } }].to_json
              },
              as: :turbo_stream

        expect(Query.find(view.reload.query_id).include_subprojects).to be(false)
      end
    end

    it "closes the dialog and replaces the tab nav and content in place" do
      perform

      expect(response.body).to have_turbo_stream(action: "closeDialog", target: "edit-resource-planner-view-dialog")
      expect(response.body).to have_turbo_stream(action: "replace", target: "resource-planners-show-page-header-component")
      expect(response.body).to have_turbo_stream(action: "replace", target: "resource-planner-views-content-component")

      expect(response.body).to include("Renamed view")
    end

    context "when another user cannot see the private planner" do
      let(:other_user) { create(:user, member_with_permissions: { project => %i[view_resource_planners] }) }

      before { login_as other_user }

      it "is not found and leaves the view unchanged" do
        perform

        expect(response).to have_http_status(:not_found)
        expect(view.reload.name).to eq("Original")
      end
    end
  end

  describe "work package picker for manually hand-picked views" do
    shared_let(:work_package) { create(:work_package, project:) }

    let(:manual_view) do
      ResourceWorkPackageList.create!(
        name: "Hand-picked",
        parent: resource_planner,
        project:,
        principal: user,
        query: Query.new_default(project:, user:).tap do |query|
          query.name = "Hand-picked query"
          query.add_filter("manual_sort", "ow", [])
          query.sort_criteria = [%w[manual_sorting asc]]
          query.save!
        end
      )
    end

    describe "GET new_work_package" do
      it "renders the search dialog" do
        get new_work_package_project_resource_planner_view_path(project, resource_planner, manual_view),
            as: :turbo_stream

        expect(response).to have_http_status(:ok)
        expect(response.body).to include(ResourcePlannerViews::WorkPackageList::AddWorkPackageDialogComponent::DIALOG_ID)
      end
    end

    describe "POST add_work_package" do
      subject(:perform) do
        post work_packages_project_resource_planner_view_path(project, resource_planner, manual_view),
             params: { work_package_id: work_package.id },
             as: :turbo_stream
      end

      it "appends the work package to the query and re-renders the list" do
        expect { perform }.to change { manual_view.query.ordered_work_packages.count }.by(1)

        expect(response).to have_http_status(:ok)
        expect(manual_view.query.ordered_work_packages.map(&:work_package)).to include(work_package)
        expect(response.body).to have_turbo_stream(action: "replace", target: "resource-planner-views-content-component")
      end

      it "does not add the same work package twice" do
        manual_view.query.ordered_work_packages.create!(work_package:, position: 1)

        expect { perform }.not_to(change { manual_view.query.ordered_work_packages.count })
      end

      it "returns a client error for a work package outside the project" do
        other = create(:work_package)

        post work_packages_project_resource_planner_view_path(project, resource_planner, manual_view),
             params: { work_package_id: other.id },
             as: :turbo_stream

        expect(response).to have_http_status(:bad_request)
      end
    end

    describe "PUT move_work_package" do
      shared_let(:other_wp) { create(:work_package, project:) }

      before do
        manual_view.query.ordered_work_packages.create!(work_package:, position: 1)
        manual_view.query.ordered_work_packages.create!(work_package: other_wp, position: 2)
      end

      def ordered_ids
        manual_view.query.ordered_work_packages.order(:position).pluck(:work_package_id)
      end

      it "moves a work package down and re-packs positions" do
        put move_work_package_project_resource_planner_view_path(
          project, resource_planner, manual_view, work_package_id: work_package.id, direction: "down"
        ), as: :turbo_stream

        expect(response).to have_http_status(:ok)
        expect(ordered_ids).to eq([other_wp.id, work_package.id])
        expect(manual_view.query.ordered_work_packages.order(:position).pluck(:position)).to eq([1, 2])
      end

      it "moves a work package to the top" do
        put move_work_package_project_resource_planner_view_path(
          project, resource_planner, manual_view, work_package_id: other_wp.id, direction: "top"
        ), as: :turbo_stream

        expect(ordered_ids).to eq([other_wp.id, work_package.id])
      end
    end

    describe "PUT reorder_work_package" do
      shared_let(:second_wp) { create(:work_package, project:) }
      shared_let(:third_wp) { create(:work_package, project:) }
      shared_let(:unlisted_wp) { create(:work_package, project:) }

      let(:list_type) { ResourceWorkPackageList::SORTABLE_LIST_TYPE }

      before do
        manual_view.query.ordered_work_packages.create!(work_package:, position: 3)
        manual_view.query.ordered_work_packages.create!(work_package: second_wp, position: 7)
        manual_view.query.ordered_work_packages.create!(work_package: third_wp, position: 12)
      end

      def reorder(moved, **params)
        put reorder_work_package_project_resource_planner_view_path(
          project, resource_planner, manual_view, work_package_id: moved.id
        ), params: { list_type:, list_id: "" }.merge(params), as: :turbo_stream
      end

      def ordered
        manual_view.query.ordered_work_packages.reorder(:position).pluck(:work_package_id, :position)
      end

      it "moves a work package to the top for a blank anchor and re-packs positions" do
        reorder(third_wp, prev_id: "")

        expect(response).to have_http_status(:ok)
        expect(ordered).to eq([[third_wp.id, 1], [work_package.id, 2], [second_wp.id, 3]])
      end

      it "moves a work package below its anchor in the middle" do
        reorder(work_package, prev_id: second_wp.id)

        expect(ordered).to eq([[second_wp.id, 1], [work_package.id, 2], [third_wp.id, 3]])
      end

      it "moves a work package to the bottom below the last one" do
        reorder(work_package, prev_id: third_wp.id)

        expect(ordered).to eq([[second_wp.id, 1], [third_wp.id, 2], [work_package.id, 3]])
      end

      it "morphs the view content" do
        reorder(work_package, prev_id: second_wp.id)

        expect(response.body).to have_turbo_stream(action: "update",
                                                   target: "resource-planner-views-content-component",
                                                   method: "morph")
      end

      shared_examples "a rejected reorder" do
        it "answers 422 without changing any position" do
          expect { request_reorder }.not_to change { ordered }

          expect(response).to have_http_status(:unprocessable_content)
          expect(response.body).to include(I18n.t(:error_invalid_list_move_anchor))
        end
      end

      context "with an anchor outside the view" do
        subject(:request_reorder) { reorder(work_package, prev_id: unlisted_wp.id) }

        it_behaves_like "a rejected reorder"
      end

      context "with an unknown anchor" do
        subject(:request_reorder) { reorder(work_package, prev_id: 0) }

        it_behaves_like "a rejected reorder"
      end

      context "with a non-canonical anchor" do
        subject(:request_reorder) { reorder(work_package, prev_id: "#{second_wp.id}junk") }

        it_behaves_like "a rejected reorder"
      end

      context "with the moved work package as its own anchor" do
        subject(:request_reorder) { reorder(work_package, prev_id: work_package.id) }

        it_behaves_like "a rejected reorder"
      end

      context "with a work package outside the view" do
        subject(:request_reorder) { reorder(unlisted_wp, prev_id: "") }

        it_behaves_like "a rejected reorder"
      end

      context "without a prev_id" do
        subject(:request_reorder) { reorder(work_package) }

        it_behaves_like "a rejected reorder"
      end

      context "with a foreign list type" do
        let(:list_type) { "status" }

        subject(:request_reorder) { reorder(work_package, prev_id: "") }

        it_behaves_like "a rejected reorder"
      end
    end

    describe "DELETE remove_work_package" do
      before { manual_view.query.ordered_work_packages.create!(work_package:, position: 1) }

      subject(:perform) do
        delete remove_work_package_project_resource_planner_view_path(
          project, resource_planner, manual_view, work_package_id: work_package.id
        ), as: :turbo_stream
      end

      it "drops the work package from the query and re-renders the list" do
        expect { perform }.to change { manual_view.query.ordered_work_packages.count }.by(-1)

        expect(response).to have_http_status(:ok)
        expect(response.body).to have_turbo_stream(action: "replace", target: "resource-planner-views-content-component")
      end
    end

    describe "authorization for changing contents on a public planner" do
      let(:resource_planner) { create(:resource_planner, project:, principal: user, public: true) }

      subject(:perform) do
        post work_packages_project_resource_planner_view_path(project, resource_planner, manual_view),
             params: { work_package_id: work_package.id },
             as: :turbo_stream
      end

      context "as a non-owner with only view_resource_planners" do
        let(:viewer) do
          create(:user, member_with_permissions: { project => %i[view_resource_planners view_work_packages] })
        end

        before { login_as viewer }

        it "denies changing the contents" do
          expect { perform }.not_to(change { manual_view.query.ordered_work_packages.count })
          expect(response).to have_http_status(:forbidden)
        end
      end

      context "as a non-owner with manage_public_resource_planners" do
        let(:manager) do
          create(:user,
                 member_with_permissions: {
                   project => %i[view_resource_planners manage_public_resource_planners view_work_packages]
                 })
        end

        before { login_as manager }

        it "allows changing the contents" do
          expect { perform }.to change { manual_view.query.ordered_work_packages.count }.by(1)
          expect(response).to have_http_status(:ok)
        end
      end
    end

    describe "DELETE destroy" do
      before { manual_view.query.ordered_work_packages.create!(work_package:, position: 1) }

      it "deletes the view and purges its query and ordered work packages" do
        query_id = manual_view.query.id

        expect do
          delete project_resource_planner_view_path(project, resource_planner, manual_view), as: :turbo_stream
        end.to change(ResourceWorkPackageList, :count).by(-1)

        expect(response).to redirect_to(project_resource_planner_path(project, resource_planner))
        expect(response).to have_http_status(:see_other)
        expect(Query.exists?(query_id)).to be(false)
        expect(OrderedWorkPackage.where(query_id:)).to be_empty
      end

      it "repoints the planner's default view when the deleted view was the default" do
        resource_planner.update!(default_view_id: manual_view.id)

        delete project_resource_planner_view_path(project, resource_planner, manual_view), as: :turbo_stream

        expect(resource_planner.reload.default_view_id).not_to eq(manual_view.id)
      end

      context "when another user cannot manage the private planner" do
        let(:other_user) { create(:user, member_with_permissions: { project => %i[view_resource_planners] }) }

        before { login_as other_user }

        it "does not delete the view" do
          expect do
            delete project_resource_planner_view_path(project, resource_planner, manual_view), as: :turbo_stream
          end.not_to change(ResourceWorkPackageList, :count)
        end
      end
    end
  end

  describe "ResourceUserCard views" do
    shared_let(:member) do
      create(:user, member_with_permissions: { project => %i[view_resource_planners] })
    end
    shared_let(:cf_section) { create(:user_custom_field_section) }
    shared_let(:skills_cf) do
      create(:user_custom_field, name: "Skills", field_format: "string", user_custom_field_section: cf_section)
    end

    let(:resource_user_card) do
      ResourceUserCard.create!(name: "People", parent: resource_planner, project:, principal: user,
                               query: UserQuery.new(name: "q", project:, principal: user).tap(&:save!))
    end

    describe "POST create" do
      it "persists a ResourceUserCard" do
        post project_resource_planner_views_path(project, resource_planner),
             params: {
               view_class_name: "ResourceUserCard",
               view: { name: "People", filter_mode: "automatic" },
               filters: [{ status: { operator: "=", values: ["active"] } }].to_json
             },
             as: :turbo_stream

        view = ResourceUserCard.last
        expect(view.name).to eq("People")
        expect(view.query).to be_a(UserQuery)
        expect(view.query.filters.map(&:name)).to contain_exactly(:status)
        expect(view).not_to be_manually_picked
      end

      it "sets the manual flag for a manual view" do
        post project_resource_planner_views_path(project, resource_planner),
             params: {
               view_class_name: "ResourceUserCard",
               view: { name: "People", filter_mode: "manual" },
               filters: [{ status: { operator: "=", values: ["active"] } }].to_json
             },
             as: :turbo_stream

        expect(ResourceUserCard.last).to be_manually_picked
      end
    end

    describe "PATCH update" do
      it "persists filter changes" do
        patch project_resource_planner_view_path(project, resource_planner, resource_user_card),
              params: {
                view: { name: "People", filter_mode: "automatic" },
                filters: [{ status: { operator: "=", values: ["active"] } }].to_json
              },
              as: :turbo_stream

        expect(resource_user_card.reload.query.filters.map(&:name)).to contain_exactly(:status)
      end
    end

    describe "card field selection" do
      it "persists the ordered card_fields on create, dropping unknown ids" do
        post project_resource_planner_views_path(project, resource_planner),
             params: {
               view_class_name: "ResourceUserCard",
               view: { name: "People", filter_mode: "automatic" },
               card_fields: "working_times #{skills_cf.column_name} bogus department"
             },
             as: :turbo_stream

        expect(ResourceUserCard.last.card_fields).to eq(["working_times", skills_cf.column_name, "department"])
      end

      it "updates the card_fields on an existing view" do
        patch project_resource_planner_view_path(project, resource_planner, resource_user_card),
              params: {
                view: { name: "People", filter_mode: "automatic" },
                card_fields: "department"
              },
              as: :turbo_stream

        expect(resource_user_card.reload.card_fields).to eq(["department"])
      end

      it "renders the draggable field selector in the configure dialog" do
        get edit_project_resource_planner_view_path(project, resource_planner, resource_user_card),
            as: :turbo_stream

        expect(response.body).to include("opce-draggable-autocompleter")
      end
    end

    describe "work package list views ignore card fields" do
      it "does not render the field selector" do
        get edit_project_resource_planner_view_path(project, resource_planner, view), as: :turbo_stream

        expect(response.body).not_to include("opce-draggable-autocompleter")
      end

      it "ignores a submitted card_fields param" do
        patch project_resource_planner_view_path(project, resource_planner, view),
              params: { view: { name: "Original" }, card_fields: "department" },
              as: :turbo_stream

        expect(response).to have_http_status(:ok)
        expect(view.reload.options).not_to have_key("card_fields")
      end
    end

    describe "POST add_user / DELETE remove_user" do
      it "adds a project member to the view" do
        expect do
          post users_project_resource_planner_view_path(project, resource_planner, resource_user_card),
               params: { user_id: member.id }, as: :turbo_stream
        end.to change { resource_user_card.query.ordered_entities.count }.by(1)
      end

      it "does not add the same user twice" do
        resource_user_card.query.ordered_entities.create!(entity: member, position: 1)

        expect do
          post users_project_resource_planner_view_path(project, resource_planner, resource_user_card),
               params: { user_id: member.id }, as: :turbo_stream
        end.not_to(change { resource_user_card.query.ordered_entities.count })
      end

      it "removes a previously added user" do
        resource_user_card.query.ordered_entities.create!(entity: member, position: 1)

        expect do
          delete remove_user_project_resource_planner_view_path(project, resource_planner, resource_user_card,
                                                                user_id: member.id), as: :turbo_stream
        end.to change { resource_user_card.query.ordered_entities.count }.by(-1)
      end
    end
  end
end
