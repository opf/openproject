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
require "rack/test"

RSpec.describe "API V3 attachments on another user's work package comment", content_type: :json do
  include Rack::Test::Methods
  include API::V3::Utilities::PathHelper
  include FileHelpers

  shared_let(:project) { create(:project, public: false) }

  shared_let(:comment_author) do
    create(:user,
           member_with_permissions: {
             project => %i[view_work_packages
                           add_work_packages
                           add_work_package_comments
                           edit_own_work_package_comments
                           edit_work_packages]
           })
  end

  shared_let(:reader) do
    create(:user,
           member_with_permissions: {
             project => %i[view_work_packages add_work_package_comments edit_own_work_package_comments]
           })
  end

  shared_let(:comment_editor) do
    create(:user,
           member_with_permissions: {
             project => %i[view_work_packages add_work_package_comments edit_work_package_comments]
           })
  end

  let(:work_package) { create(:work_package, author: comment_author, project:) }

  let(:foreign_comment) { add_comment(user: comment_author, notes: "comment by author") }
  let(:own_comment) { add_comment(user: reader, notes: "comment by reader") }

  let(:foreign_attachment) { create(:attachment, container: foreign_comment, author: comment_author) }
  let(:own_attachment) { create(:attachment, container: own_comment, author: reader) }
  let(:work_package_attachment) { create(:attachment, container: work_package, author: comment_author) }

  let(:uploaded_file) { mock_uploaded_file(name: "added.txt", content: "added") }

  def add_comment(user:, notes:, internal: false)
    work_package.add_journal(user:, notes:, audience: Journal.audience_for(internal:))
    work_package.save(validate: false)
    work_package.journals.reload.last
  end

  def upload_to(comment)
    post api_v3_paths.attachments_by_activity(comment.id),
         { metadata: { fileName: "added.txt" }.to_json, file: uploaded_file }
  end

  describe "DELETE /api/v3/attachments/:id" do
    context "when the user may edit only their own comments" do
      before { login_as(reader) }

      it "refuses to delete an attachment on another user's comment" do
        delete api_v3_paths.attachment(foreign_attachment.id)

        expect(last_response).to have_http_status(:forbidden)
        expect(Attachment.exists?(foreign_attachment.id)).to be(true)
      end

      it "deletes an attachment on the user's own comment" do
        delete api_v3_paths.attachment(own_attachment.id)

        expect(last_response).to have_http_status(:no_content)
        expect(Attachment.exists?(own_attachment.id)).to be(false)
      end

      it "refuses to delete an attachment on the work package itself" do
        delete api_v3_paths.attachment(work_package_attachment.id)

        expect(last_response).to have_http_status(:forbidden)
        expect(Attachment.exists?(work_package_attachment.id)).to be(true)
      end
    end

    context "when the user may edit any comment" do
      before { login_as(comment_editor) }

      it "deletes an attachment on another user's comment" do
        delete api_v3_paths.attachment(foreign_attachment.id)

        expect(last_response).to have_http_status(:no_content)
        expect(Attachment.exists?(foreign_attachment.id)).to be(false)
      end
    end
  end

  describe "POST /api/v3/activities/:id/attachments" do
    context "when the user may edit only their own comments" do
      before { login_as(reader) }

      it "refuses to add a file to another user's comment" do
        upload_to(foreign_comment)

        expect(last_response).to have_http_status(:forbidden)
        expect(foreign_comment.attachments.reload).to be_empty
      end

      it "adds a file to the user's own comment" do
        upload_to(own_comment)

        expect(last_response).to have_http_status(:created)
        expect(own_comment.attachments.reload.map(&:filename)).to eq(["added.txt"])
      end
    end

    context "when the user may edit any comment" do
      before { login_as(comment_editor) }

      it "adds a file to another user's comment" do
        upload_to(foreign_comment)

        expect(last_response).to have_http_status(:created)
        expect(foreign_comment.attachments.reload.map(&:filename)).to eq(["added.txt"])
      end
    end
  end

  describe "internal comments" do
    let(:internal_comment) { add_comment(user: comment_author, notes: "internal comment", internal: true) }
    let(:internal_attachment) { create(:attachment, container: internal_comment, author: comment_author) }

    shared_let(:own_internal_editor) do
      create(:user,
             member_with_permissions: {
               project => %i[view_work_packages
                             view_internal_comments
                             add_work_package_comments
                             edit_own_internal_comments]
             })
    end

    shared_let(:others_internal_editor) do
      create(:user,
             member_with_permissions: {
               project => %i[view_work_packages
                             view_internal_comments
                             add_work_package_comments
                             edit_others_internal_comments]
             })
    end

    shared_let(:public_comment_editor) do
      create(:user,
             member_with_permissions: {
               project => %i[view_work_packages
                             view_internal_comments
                             add_work_package_comments
                             edit_work_package_comments]
             })
    end

    shared_let(:public_own_editor) do
      create(:user,
             member_with_permissions: {
               project => %i[view_work_packages
                             view_internal_comments
                             add_work_package_comments
                             edit_own_work_package_comments]
             })
    end

    shared_examples "refuses files on the internal comment" do
      it "refuses to delete a file" do
        delete api_v3_paths.attachment(internal_attachment.id)

        expect(last_response).to have_http_status(:forbidden)
        expect(Attachment.exists?(internal_attachment.id)).to be(true)
      end

      it "refuses to add a file" do
        upload_to(internal_comment)

        expect(last_response).to have_http_status(:forbidden)
        expect(internal_comment.attachments.reload).to be_empty
      end
    end

    context "when the user may edit only their own internal comments" do
      let(:own_internal_comment) { add_comment(user: own_internal_editor, notes: "own internal", internal: true) }
      let(:own_internal_attachment) { create(:attachment, container: own_internal_comment, author: own_internal_editor) }

      before { login_as(own_internal_editor) }

      it_behaves_like "refuses files on the internal comment"

      it "deletes a file on the user's own internal comment" do
        delete api_v3_paths.attachment(own_internal_attachment.id)

        expect(last_response).to have_http_status(:no_content)
        expect(Attachment.exists?(own_internal_attachment.id)).to be(false)
      end

      it "adds a file to the user's own internal comment" do
        upload_to(own_internal_comment)

        expect(last_response).to have_http_status(:created)
        expect(own_internal_comment.attachments.reload.map(&:filename)).to eq(["added.txt"])
      end
    end

    context "when the user may edit any internal comment" do
      before { login_as(others_internal_editor) }

      it "deletes a file on another user's internal comment" do
        delete api_v3_paths.attachment(internal_attachment.id)

        expect(last_response).to have_http_status(:no_content)
        expect(Attachment.exists?(internal_attachment.id)).to be(false)
      end

      it "adds a file to another user's internal comment" do
        upload_to(internal_comment)

        expect(last_response).to have_http_status(:created)
        expect(internal_comment.attachments.reload.map(&:filename)).to eq(["added.txt"])
      end
    end

    context "when the user may edit any public comment" do
      before { login_as(public_comment_editor) }

      it_behaves_like "refuses files on the internal comment"
    end

    context "when the author may edit only their own public comments" do
      let(:internal_comment) { add_comment(user: public_own_editor, notes: "own internal", internal: true) }

      before { login_as(public_own_editor) }

      it_behaves_like "refuses files on the internal comment"
    end
  end

  describe "PATCH /api/v3/activities/:id" do
    before { login_as(reader) }

    it "refuses to edit another user's comment" do
      patch api_v3_paths.activity(foreign_comment.id), { comment: "edited" }.to_json

      expect(last_response).to have_http_status(:forbidden)
      expect(foreign_comment.reload.notes).to eq("comment by author")
    end
  end
end
