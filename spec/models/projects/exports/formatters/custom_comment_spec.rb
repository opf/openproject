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

RSpec.describe Projects::Exports::Formatters::CustomComment do
  shared_let(:custom_field) { create(:string_project_custom_field, :has_comment) }
  shared_let(:admin_only_field) { create(:string_project_custom_field, :admin_only, :has_comment) }
  shared_let(:project) do
    build(:project,
          custom_field_values: { custom_field.id => "value", admin_only_field.id => "value" },
          custom_comments: { custom_field.id => "A comment", admin_only_field.id => "An admin comment" })
      .tap { it.save!(validate: false) }
  end

  let(:permissions) { %i[view_project view_project_attributes] }
  let(:current_user) { create(:user, member_with_permissions: { project => permissions }) }
  let(:field) { custom_field }

  subject(:formatted) { described_class.new(field.comment_column_name).format(Project.find(project.id)) }

  before do
    login_as current_user
  end

  it "applies to custom comment attributes" do
    expect(described_class.apply?("cfc_1", :csv)).to be(true)
    expect(described_class.apply?("cf_1", :csv)).to be(false)
  end

  context "for a member allowed to view project attributes" do
    it "returns the comment text" do
      expect(formatted).to eq("A comment")
    end

    context "with an admin only custom field" do
      let(:field) { admin_only_field }

      it "returns an empty string" do
        expect(formatted).to eq("")
      end
    end

    context "with a custom field that is not enabled in the project" do
      before do
        ProjectCustomFieldProjectMapping.where(project:, custom_field_id: custom_field.id).delete_all
      end

      it "returns an empty string" do
        expect(formatted).to eq("")
      end
    end
  end

  context "for a member not allowed to view project attributes" do
    let(:permissions) { %i[view_project] }

    it "returns an empty string" do
      expect(formatted).to eq("")
    end
  end

  context "for an admin" do
    let(:current_user) { create(:admin) }
    let(:field) { admin_only_field }

    it "returns the comment text of an admin only custom field" do
      expect(formatted).to eq("An admin comment")
    end
  end

  context "with a custom field that does not exist" do
    subject(:formatted) { described_class.new("cfc_0").format(Project.find(project.id)) }

    it "returns an empty string" do
      expect(formatted).to eq("")
    end
  end
end
