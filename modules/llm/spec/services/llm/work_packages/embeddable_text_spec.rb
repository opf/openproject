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
require_module_spec_helper

RSpec.describe Llm::WorkPackages::EmbeddableText do
  describe ".for" do
    let(:work_package) { build_stubbed(:work_package, subject: "Fix login bug", description:) }

    context "with plain text description" do
      let(:description) { "Users cannot log in after password reset." }

      it "joins subject and description with a newline" do
        expect(described_class.for(work_package)).to eq("Fix login bug\nUsers cannot log in after password reset.")
      end
    end

    context "with HTML description" do
      let(:description) { "<p>Users <strong>cannot</strong> log in.</p>" }

      it "strips HTML tags" do
        expect(described_class.for(work_package)).to eq("Fix login bug\nUsers cannot log in.")
      end
    end

    context "with an HTML table in the description" do
      let(:description) do
        "<p>Intro</p><table><tr><th>Name</th><th>Status</th></tr><tr><td>Login</td><td>broken</td></tr></table>"
      end

      it "keeps the cell contents as separate words" do
        expect(described_class.for(work_package)).to eq("Fix login bug\nIntro Name Status Login broken")
      end
    end

    context "with a multi-line markdown description" do
      let(:description) { "### Steps to reproduce\n\n1. Open <strong>Settings</strong>\n2. Save" }

      it "keeps the line breaks" do
        expect(described_class.for(work_package))
          .to eq("Fix login bug\n### Steps to reproduce\n\n1. Open Settings\n2. Save")
      end
    end

    context "with nil description" do
      let(:description) { nil }

      it "uses only the subject" do
        expect(described_class.for(work_package)).to eq("Fix login bug")
      end
    end

    context "with text longer than context_window" do
      let(:description) { "Users cannot log in after password reset." }

      it "truncates subject and description together" do
        expect(described_class.for(work_package, context_window: 20)).to eq("Fix login bug\nUsers ")
      end
    end
  end

  describe ".with_digest" do
    it "loads the digest of subject and description" do
      work_package = create(:work_package, subject: "Fix bug", description: "Line one\nLine two ü")
      no_description = create(:work_package, subject: "No description", description: nil)

      digests = described_class.with_digest(WorkPackage.where(id: [work_package.id, no_description.id]))
                               .to_h { [it.id, it.embedded_text_digest] }

      expect(digests).to eq(work_package.id => Digest::MD5.hexdigest("Fix bug\nLine one\nLine two ü"),
                            no_description.id => Digest::MD5.hexdigest("No description\n"))
    end
  end
end
