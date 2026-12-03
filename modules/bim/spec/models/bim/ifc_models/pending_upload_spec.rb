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

RSpec.describe Bim::IfcModels::PendingUpload do
  let(:project) { create(:project, enabled_module_names: %w[bim]) }
  let(:attachment) { create(:pending_direct_upload, container: nil) }
  let!(:pending_upload) { described_class.create!(attachment:, project:, title: "Building") }

  it "is removed when its attachment is deleted" do
    Attachment.where(id: attachment.id).delete_all

    expect(described_class).not_to exist(pending_upload.id)
  end

  it "is removed together with abandoned uploads by the nightly attachment cleanup" do
    Attachments::CleanupUncontaineredJob.perform_now

    expect(Attachment).not_to exist(attachment.id)
    expect(described_class).not_to exist(pending_upload.id)
  end

  it "is removed when its project is deleted" do
    Project.where(id: project.id).delete_all

    expect(described_class).not_to exist(pending_upload.id)
  end
end
