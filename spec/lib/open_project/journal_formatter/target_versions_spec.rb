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

RSpec.describe OpenProject::JournalFormatter::TargetVersions do
  describe "#render", with_settings: { work_package_multiple_versions: false } do
    let(:version) { build_stubbed(:version, name: "Alpha") }
    let(:other_version) { build_stubbed(:version, name: "Beta") }
    let(:work_package) { build_stubbed(:work_package) }
    let(:journal) { build_stubbed(:work_package_journal, journable: work_package) }
    let(:instance) { described_class.new(journal) }
    # While the multiple versions feature is inactive, the single-version
    # "Version" label used across the UI is kept.
    let(:label) { "<strong>Version</strong>" }

    before do
      allow(Version).to receive(:find_by).and_return(nil)

      [version, other_version].each do |v|
        allow(Version).to receive(:find_by).with(id: v.id).and_return(v)
        # Withholding names from readers outside the project is covered in the
        # JournalFormatter::NamedAssociation spec.
        allow(v).to receive(:visible?).and_return(true)
      end
    end

    context "when setting target versions" do
      it "renders the version names as the new value" do
        expect(instance.render(:target_versions, [nil, "#{version.id},#{other_version.id}"]))
          .to eq(I18n.t(:text_journal_set_to, label:, value: "<i>Alpha, Beta</i>"))
      end
    end

    context "when changing target versions" do
      it "renders the old and new version names" do
        expect(instance.render(:target_versions, [version.id.to_s, other_version.id.to_s]))
          .to eq(I18n.t(:text_journal_changed_plain,
                        label:,
                        linebreak: nil,
                        old: "<i>Alpha</i>",
                        new: "<i>Beta</i>"))
      end
    end

    context "when removing all target versions" do
      it "renders the old version names as deleted" do
        expect(instance.render(:target_versions, ["#{version.id},#{other_version.id}", nil]))
          .to eq(I18n.t(:text_journal_deleted, label:, old: "<strike><i>Alpha, Beta</i></strike>"))
      end
    end

    context "when the journal was written for a label deletion" do
      let(:cause) { Journal::CausedByLabelDeletion.new(label_ids: [version.id], label_names: ["Alpha"]).to_hash }
      let(:journal) { build_stubbed(:work_package_journal, journable: work_package, cause:) }

      it "renders the removal of a version whose id matches the cause" do
        expect(instance.render(:target_versions, [version.id.to_s, nil]))
          .to eq(I18n.t(:text_journal_deleted, label:, old: "<strike><i>Alpha</i></strike>"))
      end
    end

    context "with a version that no longer exists" do
      it "keeps a placeholder in the deleted version's position" do
        expect(instance.render(:target_versions, [nil, "#{version.id},99999"]))
          .to eq(I18n.t(:text_journal_set_to, label:, value: "<i>Alpha, (deleted version)</i>"))
      end

      it "still shows the change when only the deleted version was removed" do
        expect(instance.render(:target_versions, ["#{version.id},99999", version.id.to_s]))
          .to eq(I18n.t(:text_journal_changed_plain,
                        label:,
                        linebreak: nil,
                        old: "<i>Alpha, (deleted version)</i>",
                        new: "<i>Alpha</i>"))
      end
    end

    context "when the multiple versions feature is active",
            with_settings: { work_package_multiple_versions: true } do
      it "labels the change with 'Target versions'" do
        expect(instance.render(:target_versions, [version.id.to_s, other_version.id.to_s]))
          .to eq(I18n.t(:text_journal_changed_plain,
                        label: "<strong>Target versions</strong>",
                        linebreak: nil,
                        old: "<i>Alpha</i>",
                        new: "<i>Beta</i>"))
      end
    end

    context "with html: false" do
      it "renders plain text" do
        expect(instance.render(:target_versions, [version.id.to_s, other_version.id.to_s], html: false))
          .to eq(I18n.t(:text_journal_changed_plain,
                        label: "Version",
                        linebreak: nil,
                        old: "Alpha",
                        new: "Beta"))
      end
    end
  end
end
