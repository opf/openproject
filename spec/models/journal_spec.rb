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

RSpec.describe Journal do
  it_behaves_like "acts_as_attachable included" do
    let(:project) { create(:project) }
    let(:work_package) { create(:work_package, project:) }
    let(:model_instance) { create(:work_package_journal, journable: work_package, version: 2) }

    let(:user_with_permission) do
      create(:user,
             member_with_permissions: {
               project => %i[edit_own_work_package_comments edit_work_package_comments]
             })
    end

    describe "#attachments_visible?" do
      context "with a internal journal" do
        let(:internal_journal) { build_stubbed(:work_package_journal, journable: work_package, internal: true) }

        context "with the user having the internal permission" do
          let(:user_with_internal_permission) do
            create(:user, member_with_permissions: { project => %i[view_work_packages view_internal_comments] })
          end

          let(:current_user) { user_with_internal_permission }

          before do
            login_as(current_user)
          end

          it "is visible" do
            expect(internal_journal).to be_attachments_visible
          end
        end

        context "with the user not having the internal permission" do
          it "returns false" do
            expect(internal_journal).not_to be_attachments_visible
          end
        end
      end

      context "with a non-project-member who has the work package shared with them" do
        let(:shared_user) { create(:user) }
        let(:journal) { create(:work_package_journal, journable: work_package, version: 2) }

        before do
          create(:work_package_member, entity: work_package, user: shared_user,
                                       roles: [create(:view_work_package_role)])
          login_as(shared_user)
        end

        it "is visible" do
          expect(journal).to be_attachments_visible(shared_user)
        end

        context "when the journal is internal" do
          let(:journal) { create(:work_package_journal, journable: work_package, version: 2, internal: true) }

          it "is not visible without the internal comments permission" do
            expect(journal).not_to be_attachments_visible(shared_user)
          end
        end
      end
    end
  end

  describe "#visible?" do
    let(:work_package) { create(:work_package) }
    let(:journal) { create(:work_package_journal, journable: work_package, version: 2) }

    let(:user_with_internal_permission) do
      create(:user,
             member_with_permissions: { work_package.project => %i[view_work_packages
                                                                   view_internal_comments] })
    end

    let(:user_with_view_work_packages_permission) do
      create(:user,
             member_with_permissions: { work_package.project => %i[view_work_packages] })
    end

    context "with a internal journal" do
      before do
        journal.update!(internal: true)
      end

      context "with the user having view permission for internal journals" do
        before do
          login_as(user_with_internal_permission)
        end

        it "is visible" do
          expect(journal).to be_visible
        end
      end

      context "with the user not having view permission for internal journals" do
        before do
          login_as(user_with_view_work_packages_permission)
        end

        it "is not visible" do
          expect(journal).not_to be_visible
        end
      end
    end

    context "with a journal that is not internal" do
      before do
        journal.update!(internal: false)
        login_as(user_with_view_work_packages_permission)
      end

      context "and the user has permission to view public journals" do
        it "is visible" do
          expect(journal).to be_visible
        end
      end
    end
  end

  describe "#journable" do
    it "raises no error on a new journal without a journable" do
      expect(described_class.new.journable)
        .to be_nil
    end
  end

  describe "#render_detail" do
    let(:journal) { build_stubbed(:work_package_journal) }
    let(:field) { "some_field" }
    let(:values) { [nil, "value"] }
    let(:formatter) { instance_double(JournalFormatter::Base) }

    before do
      allow(journal).to receive(:lookup_formatter_config)
        .with(field)
        .and_return({ formatter_key: :some_formatter, view_permission: :some_permission })
      allow(journal).to receive(:formatter_instance)
        .with(:some_formatter)
        .and_return(formatter)
    end

    context "when the formatter grants permission" do
      before do
        allow(formatter).to receive(:permission_granted?).with(:some_permission, key: field).and_return(true)
        allow(formatter).to receive(:render).and_return("rendered detail")
      end

      it "renders the detail" do
        expect(journal.render_detail([field, values])).to eq("rendered detail")
      end
    end

    context "when the formatter denies permission" do
      before do
        allow(formatter).to receive(:permission_granted?).with(:some_permission, key: field).and_return(false)
      end

      # The denied message itself is JournalFormatter#render_permission_denied_message's
      # concern (see below), not the formatter's, so #render_detail never calls the
      # formatter for it.
      it "renders the permission denied message instead of the detail" do
        expect(journal.render_detail([field, values]))
          .to be_html_safe.and eq("<em>#{I18n.t(:text_journal_permission_denied)}</em>")
      end

      it "does not call render" do
        allow(formatter).to receive(:render)

        journal.render_detail([field, values])

        expect(formatter).not_to have_received(:render)
      end
    end
  end

  describe "#render_permission_denied_message" do
    let(:journal) { build_stubbed(:work_package_journal) }

    context "with html requested" do
      it "wraps the message in an em tag" do
        expect(journal.render_permission_denied_message(html: true))
          .to be_html_safe.and eq("<em>#{I18n.t(:text_journal_permission_denied)}</em>")
      end
    end

    context "without html requested" do
      it "wraps the message in underscores" do
        expect(journal.render_permission_denied_message(html: false))
          .to eq("_#{I18n.t(:text_journal_permission_denied)}_")
      end
    end
  end

  describe "#notifications" do
    let(:work_package) { create(:work_package) }
    let(:journal) { work_package.journals.first }
    let!(:notification) do
      create(:notification,
             journal:,
             resource: work_package)
    end

    it "has a notifications association" do
      expect(journal.notifications)
        .to contain_exactly(notification)
    end

    it "destroys the associated notifications upon journal destruction" do
      expect { journal.destroy }
        .to change(Notification, :count).from(1).to(0)
    end
  end

  describe "#data" do
    let(:work_package) { create(:work_package) }
    let(:wiki_page) { create(:wiki_page) }
    let(:work_package_journal) { work_package.journals.first }
    let(:wiki_page_journal) { wiki_page.journals.first }

    it "derives the data type from the journable type when loaded" do
      expect(described_class.find(work_package_journal.id).data_type)
        .to eq "Journal::WorkPackageJournal"
    end

    it "does not mark the loaded journal as changed" do
      expect(described_class.find(work_package_journal.id))
        .not_to be_changed
    end

    it "does not touch the journal when saving it unchanged" do
      journal = described_class.find(work_package_journal.id)

      expect { journal.save! }
        .not_to change { journal.reload.updated_at }
    end

    it "loads without the journable type being selected" do
      expect(described_class.select(:id).find(work_package_journal.id).data_type)
        .to be_nil
    end

    it "has no data type for a journable type that no longer exists" do
      journal = create(:work_package_journal, journable: work_package, version: 2)
      journal.update_column(:journable_type, "MeetingContent")

      expect(described_class.find(journal.id).data_type)
        .to be_nil
    end

    it "is the data row referencing the journal" do
      expect(described_class.find(work_package_journal.id).data)
        .to eq Journal::WorkPackageJournal.find_by(journal_id: work_package_journal.id)
    end

    it "preloads the data of journals of different types with one query per data table" do
      ids = [work_package_journal.id, wiki_page_journal.id]

      queries = []
      subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
        queries << payload[:sql] if payload[:sql].include?("_journals")
      end

      journals = described_class.where(id: ids).includes(:data).to_a
      journals.each(&:data)

      ActiveSupport::Notifications.unsubscribe(subscriber)

      expect(journals.map { it.data.class })
        .to contain_exactly(Journal::WorkPackageJournal, Journal::WikiPageJournal)
      expect(queries.grep(/FROM "(work_package|wiki_page)_journals"/).size)
        .to eq 2
    end

    it "is deleted along with the journal" do
      data_id = work_package_journal.data.id

      work_package_journal.destroy

      expect(Journal::WorkPackageJournal.where(id: data_id))
        .to be_empty
    end
  end
end
