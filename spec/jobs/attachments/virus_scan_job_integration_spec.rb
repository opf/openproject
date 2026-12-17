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
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "rails_helper"

# We just use with_direct_uploads here to make sure the
# FogAttachment class is defined and Fog is mocked.
RSpec.describe Attachments::VirusScanJob, "integration", :with_direct_uploads,
               with_ee: %i[virus_scanning],
               with_settings: { antivirus_scan_mode: :clamav_socket } do
  let(:attachment) do
    FogAttachment.create!(author: create(:user),
                          container: create(:work_package),
                          file: Rails.root.join("spec/fixtures/files/testfile-utf8.txt").open,
                          status: :uploaded)
  end
  let(:client_double) { instance_double(ClamAV::Client, execute: response) }

  before do
    allow(ClamAV::Client).to receive(:new).and_return(client_double)
  end

  def reloaded_attachment
    FogAttachment.find(attachment.id)
  end

  shared_examples "keeps the remote file" do |status|
    it "updates the status and keeps the file in the remote storage" do
      Rails.application.executor.wrap { described_class.perform_now(attachment) }

      expect(reloaded_attachment.status).to eq(status)
      expect(reloaded_attachment.file.file).to exist
    end
  end

  context "when no virus is found" do
    let(:response) { ClamAV::SuccessResponse.new("ok") }

    it_behaves_like "keeps the remote file", "scanned"
  end

  context "when a virus is found and the action is quarantine",
          with_settings: { antivirus_scan_action: :quarantine } do
    let(:response) { ClamAV::VirusResponse.new("ok", "Eicar-Test-Signature") }

    it_behaves_like "keeps the remote file", "quarantined"
  end
end
