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

RSpec.shared_examples "a formatter suppressing records named by the deletion cause" do
  context "when the journal was written for the deletion of the removed record" do
    let(:journal) { build_stubbed(:work_package_journal, journable: work_package, cause: deletion_cause) }

    it "renders nothing when only that record was removed" do
      expect(instance.render(field, [record.id.to_s, nil])).to be_nil
    end

    it "renders the change when another record was removed as well" do
      expect(instance.render(field, ["#{record.id},#{other_record.id}", nil]))
        .to eq(I18n.t(:text_journal_deleted,
                      label: field_label,
                      old: "<strike><i>#{record.name}, #{other_record.name}</i></strike>"))
    end

    it "renders the change when another record was added as well" do
      expect(instance.render(field, [record.id.to_s, other_record.id.to_s]))
        .to eq(I18n.t(:text_journal_changed_plain,
                      label: field_label,
                      linebreak: nil,
                      old: "<i>#{record.name}</i>",
                      new: "<i>#{other_record.name}</i>"))
    end
  end

  context "when the deletion cause belongs to another record type" do
    let(:other_type) do
      [Journal::CausedByLabelDeletion, Journal::CausedByCategoryDeletion]
        .map { it::TYPE }
        .find { it != deletion_cause["type"] }
    end
    let(:journal) do
      build_stubbed(:work_package_journal, journable: work_package, cause: deletion_cause.merge("type" => other_type))
    end

    it "renders the removal" do
      expect(instance.render(field, [record.id.to_s, nil]))
        .to eq(I18n.t(:text_journal_deleted, label: field_label, old: "<strike><i>#{record.name}</i></strike>"))
    end
  end
end
