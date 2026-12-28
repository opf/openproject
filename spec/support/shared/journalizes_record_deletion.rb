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

RSpec.shared_examples "a delete service journalizing the affected work packages" do
  def enqueued_work_package_ids
    enqueued_jobs
      .select { it["job_class"] == job_class.name }
      .map { it["arguments"].first["work_package_ids"] }
  end

  it "enqueues a single journalization job for them, on behalf of the service user" do
    ids = affected_work_package_ids

    service.call

    expect(job_class).to have_been_enqueued.exactly(:once)
    expect(job_class).to have_been_enqueued.with(work_package_ids: ids, **job_arguments, user_id: service_user.id)
  end

  it "locks the record" do
    affected_work_package_ids
    allow(record).to receive(:lock!).and_call_original

    service.call

    expect(record).to have_received(:lock!)
  end

  it "enqueues the journalization in slices" do
    stub_const("#{described_class}::WORK_PACKAGES_PER_JOB", 2)
    ids = affected_work_package_ids + [add_affected_work_package, add_affected_work_package]
    clear_enqueued_jobs

    service.call

    expect(enqueued_work_package_ids.map(&:size)).to eq([2, 1])
    expect(enqueued_work_package_ids.flatten).to match_array(ids)
  end

  context "when no work package is affected" do
    let(:service) { described_class.new(user: service_user, model: unaffected_record) }

    before do
      service
      clear_enqueued_jobs
    end

    it "enqueues nothing" do
      service.call

      expect(enqueued_jobs).to be_empty
    end
  end

  context "when a concurrent request already deleted the record" do
    before do
      affected_work_package_ids
      record.class.where(id: record.id).delete_all
      clear_enqueued_jobs
    end

    it "succeeds without enqueueing anything" do
      expect(service.call).to be_success
      expect(enqueued_jobs).to be_empty
    end
  end

  context "when the record cannot be destroyed" do
    before do
      affected_work_package_ids
      allow(record).to receive(:destroy).and_return(false)
      clear_enqueued_jobs
    end

    it "fails and enqueues nothing" do
      expect(service.call).to be_failure
      expect(enqueued_jobs).to be_empty
    end
  end

  context "without the permission" do
    let(:service) { described_class.new(user: create(:user), model: record) }
    let!(:result) do
      affected_work_package_ids
      service
      clear_enqueued_jobs
      service.call
    end

    it "fails as unauthorized" do
      expect(result).to be_failure
      expect(result.errors.symbols_for(:base)).to include(:error_unauthorized)
    end

    it "keeps the record" do
      expect(record.class.where(id: record.id)).to exist
    end

    it "enqueues nothing" do
      expect(enqueued_jobs).to be_empty
    end
  end
end
