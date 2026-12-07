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

RSpec.describe Journal::WorkPackageJournal do
  describe ".allowed_to" do
    subject(:allowed) { described_class.allowed_to(user, :view_work_packages).pluck(:project_id) }

    shared_let(:visible_project) { create(:project) }
    shared_let(:hidden_project) { create(:project) }
    shared_let(:role) { create(:project_role, permissions: %i[view_work_packages]) }

    shared_let(:work_package) do
      create(:work_package,
             project: hidden_project,
             journals: {
               2.days.ago => { project_id: visible_project.id },
               1.day.ago => { project_id: hidden_project.id }
             })
    end

    context "for a member of the project of only some of the journals" do
      let(:user) { create(:user, member_with_roles: { visible_project => role }) }

      it "returns the journals from while the work package was in that project" do
        expect(allowed).to eq [visible_project.id]
      end
    end

    context "for a user the work package is shared with" do
      let(:user) { create(:user) }

      before do
        create(:work_package_member, entity: work_package, user:, roles: [create(:view_work_package_role)])
      end

      it "returns every journal of the work package" do
        expect(allowed).to contain_exactly(visible_project.id, hidden_project.id)
      end
    end

    context "for an admin" do
      let(:user) { create(:admin) }

      before { hidden_project.update_column(:active, false) }

      it "decides by the journal's project rather than the work package's current one" do
        expect(allowed).to eq [visible_project.id]
      end
    end

    context "for a locked user" do
      let(:user) { create(:user, :locked, member_with_roles: { visible_project => role }) }

      it { is_expected.to be_empty }
    end
  end

  describe "#render_detail" do
    shared_let(:type) { create(:type) }
    shared_let(:other_type) { create(:type) }
    shared_let(:project) { create(:project, types: [type]) }

    shared_let(:visible_custom_field) do
      create(:boolean_wp_custom_field, types: [type])
    end
    shared_let(:hidden_custom_field) do
      create(:boolean_wp_custom_field, types: [other_type])
    end

    shared_let(:work_package) { create(:work_package, project:, type:) }

    let(:journal) { work_package.last_journal }

    current_user { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }

    it "renders a custom field on the work package's type normally" do
      rendered = journal.render_detail(["custom_fields_#{visible_custom_field.id}", [nil, "t"]])

      expect(rendered).to include(visible_custom_field.name)
      expect(rendered).not_to include(I18n.t(:text_journal_permission_denied))
    end

    it "hides a custom field that is not on the work package's type" do
      rendered = journal.render_detail(["custom_fields_#{hidden_custom_field.id}", [nil, "t"]])

      expect(rendered).not_to include(hidden_custom_field.name)
      expect(rendered).to include(I18n.t(:text_journal_permission_denied))
    end

    it "renders a custom field that has since been deleted as such" do
      deleted = create(:string_wp_custom_field, types: [type])
      key = "custom_fields_#{deleted.id}"
      deleted.destroy!

      rendered = journal.render_detail([key, ["894", nil]])

      expect(rendered).to include(I18n.t(:label_deleted_custom_field))
      expect(rendered).not_to include(I18n.t(:text_journal_permission_denied))
    end

    it "does not render a permission error on a journal created after a custom field was deleted",
       with_settings: { journal_aggregation_time_minutes: 0 } do
      custom_field = create(:list_wp_custom_field, types: [type])
      updated_work_package = create(:work_package, project:, type:, subject: "Before")
      updated_work_package.update!(custom_field_values: { custom_field.id => custom_field.custom_options.first.id })
      custom_field.destroy!

      updated_work_package.reload.update!(subject: "After")

      last_journal = updated_work_package.last_journal
      rendered = last_journal.details.filter_map { |detail| last_journal.render_detail(detail) }

      expect(rendered).to contain_exactly(a_string_including("After"),
                                          a_string_including(I18n.t(:label_deleted_custom_field)))
    end

    describe "the backing visibility check (N+1 guard)" do
      let(:formatter) { OpenProject::JournalFormatter::CustomField.new(journal) }

      it "does not re-query the visible custom field ids for a project already checked" do
        formatter.send(:visible_work_package_custom_field_ids, project) # warms the cache

        expect { formatter.send(:visible_work_package_custom_field_ids, project) }.to have_a_query_limit(0)
      end
    end
  end
end
