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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "rails_helper"

RSpec.describe "Toggling the public state of a project list", :skip_csrf, type: :rails_request do
  shared_let(:owner) { create(:user) }
  shared_let(:editor) { create(:user) }
  shared_let(:edit_role) { create(:edit_project_query_role) }

  let(:public_state) { false }
  let!(:query) { create(:project_query, user: owner, public: public_state) }

  before do
    create(:project_query_member, entity: query, principal: editor, roles: [edit_role])
  end

  def toggle(value)
    post toggle_public_project_query_path(query), params: { value: }
  end

  context "as a user with edit access to the list" do
    current_user { editor }

    it "keeps a private list private" do
      toggle("1")

      expect(query.reload).not_to be_public
    end

    context "when the list is public" do
      let(:public_state) { true }

      it "keeps the list public" do
        toggle("0")

        expect(query.reload).to be_public
      end
    end
  end

  context "as the owner of the list" do
    current_user { owner }

    it "keeps a private list private" do
      toggle("1")

      expect(query.reload).not_to be_public
    end

    context "when the list is public" do
      let(:public_state) { true }

      it "keeps the list public" do
        toggle("0")

        expect(query.reload).to be_public
      end
    end
  end

  context "as a user allowed to manage public lists" do
    current_user do
      create(:user, global_permissions: %i[manage_public_project_queries]).tap do |user|
        create(:project_query_member, entity: query, principal: user, roles: [edit_role])
      end
    end

    it "publishes the list" do
      toggle("1")

      expect(query.reload).to be_public
    end

    context "when the list is public" do
      let(:public_state) { true }

      it "unpublishes the list" do
        toggle("0")

        expect(query.reload).not_to be_public
      end
    end
  end
end
