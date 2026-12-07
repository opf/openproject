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

RSpec.describe OpenProject::Bim::BcfXml::Exporter do
  let(:query) { build(:global_query) }
  let(:work_package) { create(:work_package) }
  let(:admin) { create(:admin) }
  let(:current_user) { admin }

  before do
    work_package
    login_as current_user
  end

  subject { described_class.new(query) }

  context "one WP without BCF issue associated" do
    it "#work_packages" do
      expect(subject.work_packages.count).to be(0)
    end
  end

  context "one WP with BCF issue associated" do
    let(:bcf_issue) { create(:bcf_issue_with_comment, work_package:) }

    before do
      bcf_issue
    end

    it "#work_packages" do
      expect(subject.work_packages.count).to be(1)
    end
  end

  context "with a historic query containing a work package that is currently invisible",
          with_ee: %i[baseline_comparison] do
    let(:project) { create(:project) }
    let(:private_project) { create(:project) }
    let(:current_user) do
      create(:user, member_with_permissions: { project => %i[view_work_packages export_work_packages] })
    end
    let(:historic_time) { 2.days.ago }
    let(:move_time) { 1.day.ago }
    let(:work_package) do
      create(
        :work_package,
        project: private_project,
        subject: "Private subject",
        journals: {
          historic_time => { project_id: project.id, subject: "Historic subject" },
          move_time => { project_id: private_project.id, subject: "Private subject" }
        }
      )
    end
    let(:query) do
      build(:query, user: current_user, project: nil).tap do |query|
        query.filters.clear
        query.timestamps = [Timestamp.new(historic_time + 1.hour)]
      end
    end
    let(:bcf_issue) { create(:bcf_issue_with_comment, work_package:) }

    before do
      bcf_issue
    end

    it "does not export the currently invisible work package" do
      expect(subject.work_packages).to be_empty
    end
  end

  describe "#topic_folder_for" do
    let(:dir) { Dir.mktmpdir }

    after { FileUtils.remove_entry(dir) }

    it "creates a folder for a valid uuid" do
      issue = instance_double(Bim::Bcf::Issue, uuid: SecureRandom.uuid)
      folder = subject.send(:topic_folder_for, dir, issue)
      expect(File.directory?(folder)).to be(true)
      expect(folder).to eq(File.join(dir, issue.uuid))
    end

    it "raises rather than creating a folder for an invalid uuid" do
      issue = instance_double(Bim::Bcf::Issue, uuid: "../../../../tmp/")
      expect { subject.send(:topic_folder_for, dir, issue) }
        .to raise_error(ArgumentError, /invalid uuid/)
      expect(Dir.children(dir)).to be_empty
    end
  end
end
