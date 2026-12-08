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

RSpec.describe Attachments::VirusRescanJob, "integration", :with_direct_uploads,
               with_ee: %i[virus_scanning],
               with_settings: { antivirus_scan_mode: :clamav_socket } do
  let!(:attachment) do
    FogAttachment.create!(author: create(:user),
                          container: create(:work_package),
                          file: Rails.root.join("spec/fixtures/files/testfile-utf8.txt").open,
                          status: :rescan)
  end
  let(:client_double) { instance_double(ClamAV::Client, execute: ClamAV::SuccessResponse.new("ok")) }

  before do
    allow(ClamAV::Client).to receive(:new).and_return(client_double)
    allow(Attachment).to receive(:status_rescan).and_return(FogAttachment.where(status: :rescan))
  end

  it "scans the attachment and keeps the file in the remote storage" do
    Rails.application.executor.wrap { described_class.perform_now }

    attachment.reload
    expect(attachment).to be_status_scanned
    expect(attachment.file.file).to exist
  end
end
