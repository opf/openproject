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

RSpec.describe Documents::CopyService, type: :model do
  shared_let(:role) { create(:project_role, permissions: [:manage_documents]) }
  shared_let(:user) { create(:user) }
  shared_let(:project) { create(:project) }
  shared_let(:document_type) { create(:document_type) }

  let(:document) { create(:document, project:, type: document_type, title: "Original", description: "My description") }
  let(:service) { described_class.new(user:, document:) }

  before do
    create(:member, user:, project:, roles: [role])
  end

  describe "#call" do
    context "with default destination (same project)" do
      subject(:result) { service.call }

      it "succeeds" do
        expect(result).to be_success
      end

      it "creates a new document with a (copy) title suffix" do
        expect { result }.to change(Document, :count).by(1)
        expect(result.result.title).to eq("Original (copy)")
      end

      it "copies description and type" do
        expect(result.result.description).to eq("My description")
        expect(result.result.type).to eq(document_type)
      end

      it "places the copy in the same project" do
        expect(result.result.project).to eq(project)
      end
    end

    context "with a different destination project" do
      let(:other_project) { create(:project) }

      before do
        create(:member, user:, project: other_project, roles: [role])
      end

      subject(:result) { service.call(destination_project: other_project) }

      it "places the copy in the destination project" do
        expect(result).to be_success
        expect(result.result.project).to eq(other_project)
      end
    end

    context "when the user lacks permission in the destination project" do
      let(:other_project) { create(:project) }

      subject(:result) { service.call(destination_project: other_project) }

      it "fails with an authorization error" do
        expect(result).not_to be_success
        expect(result.errors[:base]).to include(:error_unauthorized)
      end
    end

    context "with a collaborative document" do
      let(:document) { create(:document, :collaborative, project:, type: document_type) }

      it "includes content_binary in the copied document attrs" do
        document.content_binary = "binary content"
        document.save!

        result = service.call

        expect(result).to be_success
        expect(result.result.content_binary).to eq("binary content")
      end
    end

    context "when the document has attachments" do
      let!(:attachment) { create(:attachment, container: document, author: user) }

      it "copies attachments to the new document" do
        result = service.call

        expect(result).to be_success
        expect(result.result.attachments.count).to eq(1)
        expect(result.result.attachments.first.filename).to eq(attachment.filename)
      end

      it "does not modify the original document's attachments" do
        expect { service.call }.not_to change { document.attachments.count }
      end
    end
  end
end
