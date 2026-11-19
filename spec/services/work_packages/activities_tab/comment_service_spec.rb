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

RSpec.describe WorkPackages::ActivitiesTab::CommentService do
  let(:work_package) { build_stubbed(:work_package) }
  let(:user) { build_stubbed(:user) }
  let(:journal) { build_stubbed(:work_package_journal) }
  let(:add_result) { ServiceResult.success(result: journal) }
  let(:add_service) { instance_double(AddWorkPackageNoteService, call: add_result) }
  let(:reply) do
    instance_double(WorkPackages::CommentAudience,
                    key: "email_reply",
                    label: "Reply to recipients",
                    internal?: false,
                    available?: reply_available,
                    deliver: nil)
  end
  let(:reply_available) { true }
  let(:update_service) { instance_double(Journals::UpdateService, call: nil) }
  let(:sanitizer) { WorkPackages::ActivitiesTab::InternalCommentMentionsSanitizer }

  def service(params)
    described_class.new(work_package:, user:, params: ActionController::Parameters.new(params))
  end

  before do
    allow(AddWorkPackageNoteService).to receive(:new).with(user:, work_package:).and_return(add_service)
    allow(Journals::UpdateService).to receive(:new).and_return(update_service)
    allow(sanitizer).to receive(:sanitize).and_return("sanitized")
    allow(work_package.project).to receive(:internal_comments_enabled?).and_return(true)
    allow(user).to receive(:allowed_in_project?).with(:add_internal_comments, work_package.project).and_return(true)
    allow(WorkPackages::CommentAudiences).to receive(:find).and_call_original
    allow(WorkPackages::CommentAudiences).to receive(:find).with("email_reply").and_return(reply)
  end

  describe "#add" do
    it "writes the raw notes for a regular comment and notifies by default" do
      service(journal: { notes: "hi", audience: "regular" }).add

      expect(add_service).to have_received(:call).with("hi", send_notifications: true, audience: "regular")
      expect(sanitizer).not_to have_received(:sanitize)
    end

    it "sanitizes the notes for an internal comment" do
      service(journal: { notes: "raw", audience: "internal" }).add

      expect(sanitizer).to have_received(:sanitize).with(work_package, "raw")
      expect(add_service).to have_received(:call).with("sanitized", send_notifications: true, audience: "internal")
    end

    it "leaves the audience to the contract when none is given" do
      service(journal: { notes: "hi" }).add

      expect(add_service).to have_received(:call).with("hi", send_notifications: true, audience: nil)
    end

    it "passes an unknown audience on, so the contract rejects it" do
      allow(add_service).to receive(:call).and_return(ServiceResult.failure)

      service(journal: { notes: "hi", audience: "pigeon" }).add

      expect(add_service).to have_received(:call).with("hi", send_notifications: true, audience: "pigeon")
    end

    it "writes the comment and delivers it to the audience" do
      service(journal: { notes: "hi", audience: "email_reply" }).add

      expect(add_service).to have_received(:call).with("hi", send_notifications: true, audience: "email_reply")
      expect(sanitizer).not_to have_received(:sanitize)
      expect(reply).to have_received(:deliver).with(journal)
    end

    context "when the delivery fails" do
      before do
        allow(reply).to receive(:deliver).and_raise(StandardError, "SMTP is down")
        allow(OpenProject.logger).to receive(:error)
      end

      it "keeps the written comment and logs the error" do
        result = service(journal: { notes: "hi", audience: "email_reply" }).add

        expect(result).to be_success
        expect(OpenProject.logger).to have_received(:error).with(/email_reply failed/, exception: an_instance_of(StandardError))
      end
    end

    context "when the audience is not available" do
      let(:reply_available) { false }

      it "writes nothing and fails with the reason" do
        result = service(journal: { notes: "hi", audience: "email_reply" }).add

        expect(result).to be_failure
        expect(result.errors.full_messages).to eq(["Reply to recipients is not available for this work package."])
        expect(reply).to have_received(:available?).with(work_package:, user:)
        expect(add_service).not_to have_received(:call)
        expect(reply).not_to have_received(:deliver)
      end
    end

    context "when the comment cannot be written" do
      let(:add_result) { ServiceResult.failure }

      it "delivers nothing" do
        service(journal: { notes: "hi", audience: "email_reply" }).add

        expect(reply).not_to have_received(:deliver)
      end
    end

    it "honors an explicit notify=false flag" do
      service(journal: { notes: "hi", audience: "regular" }, notify: "false").add

      expect(add_service).to have_received(:call).with("hi", send_notifications: false, audience: "regular")
    end
  end

  describe "#update" do
    let(:regular_journal) { build_stubbed(:work_package_journal, audience: :regular) }
    let(:internal_journal) { build_stubbed(:work_package_journal, audience: :internal) }

    it "writes the raw notes for a regular comment" do
      service(journal: { notes: "edit" }).update(regular_journal)

      expect(Journals::UpdateService).to have_received(:new).with(model: regular_journal, user:)
      expect(update_service).to have_received(:call).with(notes: "edit")
      expect(sanitizer).not_to have_received(:sanitize)
    end

    it "sanitizes the notes when the comment is internal" do
      service(journal: { notes: "raw" }).update(internal_journal)

      expect(update_service).to have_received(:call).with(notes: "sanitized")
    end
  end

  describe "#sanitized_notes" do
    it "passes the raw notes through the mentions sanitizer" do
      expect(service(journal: { notes: "raw" }).sanitized_notes).to eq("sanitized")
      expect(sanitizer).to have_received(:sanitize).with(work_package, "raw")
    end
  end
end
