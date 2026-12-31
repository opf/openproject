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

require "spec_helper"

RSpec.describe Documents::MoveService, type: :model do
  shared_let(:role) { create(:project_role, permissions: [:manage_documents]) }
  shared_let(:user) { create(:user) }
  shared_let(:source_project) { create(:project) }
  shared_let(:destination_project) { create(:project) }
  shared_let(:document_type) { create(:document_type) }

  let(:document) { create(:document, project: source_project, type: document_type) }
  let(:service) { described_class.new(user:, document:) }

  before do
    create(:member, user:, project: source_project, roles: [role])
    create(:member, user:, project: destination_project, roles: [role])
  end

  describe "#call" do
    subject(:result) { service.call(destination_project:) }

    it "succeeds" do
      expect(result).to be_success
    end

    it "moves the document to the destination project" do
      expect { result }.to change { document.reload.project }.from(source_project).to(destination_project)
    end

    it "does not create a new document" do
      expect { result }.not_to change(Document, :count)
    end

    context "when the user lacks permission in the source project" do
      before do
        Member.find_by(user:, project: source_project).destroy
      end

      it "fails with an authorization error" do
        expect(result).not_to be_success
        expect(result.errors[:base]).to include(:error_unauthorized)
      end
    end

    context "when the user lacks permission in the destination project" do
      before do
        Member.find_by(user:, project: destination_project).destroy
      end

      it "fails with an authorization error" do
        expect(result).not_to be_success
        expect(result.errors[:base]).to include(:error_unauthorized)
      end
    end
  end
end
