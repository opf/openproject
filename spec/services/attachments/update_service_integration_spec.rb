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

RSpec.describe Attachments::UpdateService, "integration" do
  subject(:call) { described_class.new(model: attachment, user:).call(params) }

  shared_let(:project) { create(:project) }
  shared_let(:user) { create(:user, member_with_permissions: { project => %i[view_work_packages edit_work_packages] }) }
  shared_let(:work_package) { create(:work_package, project:) }

  let(:attachment) { create(:attachment, container: work_package, author: user, filename: "image.png") }

  context "when renaming" do
    let(:params) { { display_name: "login error (step 2).png" } }

    it "keeps the stored file and changes the name shown and downloaded" do
      expect(call).to be_success

      attachment.reload
      expect(attachment.filename).to eq "login_error__step_2_.png"
      expect(attachment.stored_filename).to eq "image.png"
      expect(attachment.content_disposition).to end_with "; filename=login_error__step_2_.png"
      expect(attachment.file.read).to be_present
    end

    it "indexes the new name for the attachment file name filter" do
      call

      expect(Attachment.where(id: attachment.id)
                       .where("file_tsv @@ to_tsquery(?, ?)", OpenProject::Configuration.main_content_language, "login"))
        .to exist
    end

    it "does not add a journal to the container" do
      expect { call }.not_to change { work_package.journals.count }
    end
  end

  context "when renaming back to the stored name" do
    let(:attachment) do
      create(:attachment, container: work_package, author: user, filename: "image.png", display_name: "login-error.png")
    end
    let(:params) { { display_name: "image.png" } }

    it "clears the display name" do
      expect(call).to be_success
      expect(attachment.reload.display_name).to be_nil
      expect(attachment.filename).to eq "image.png"
    end
  end

  context "when changing the extension" do
    let(:params) { { display_name: "image.html" } }

    it "fails and keeps the name" do
      expect(call).to be_failure
      expect(call.errors.symbols_for(:display_name)).to eq [:extension_changed]
      expect(attachment.reload.filename).to eq "image.png"
    end
  end

  context "when changing the description" do
    let(:params) { { description: "Error shown after the login" } }

    it "saves it" do
      expect(call).to be_success
      expect(attachment.reload.description).to eq "Error shown after the login"
    end
  end

  context "without permission to delete the attachment" do
    let(:viewer) { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }
    let(:params) { { display_name: "login-error.png" } }

    subject(:call) { described_class.new(model: attachment, user: viewer).call(params) }

    it "fails" do
      expect(call).to be_failure
      expect(call.errors.symbols_for(:base)).to eq [:error_unauthorized]
      expect(attachment.reload.display_name).to be_nil
    end
  end
end
