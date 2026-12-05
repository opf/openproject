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

RSpec.describe Llm::PruneHealthReportsJob do
  shared_let(:provider) { create(:inference_provider) }

  def report(created_at:, subject: provider)
    subject.health_reports.create!(
      results: [HealthReport::ResultGroup.new(key: :configuration, results: [])],
      created_at:
    )
  end

  it "deletes reports that are both old and beyond the retention count" do
    stub_const("#{described_class}::KEEP", 2)
    oldest = report(created_at: 300.days.ago)
    report(created_at: 200.days.ago)
    report(created_at: 100.days.ago)

    expect { described_class.perform_now }.to change { HealthReport.exists?(oldest.id) }.from(true).to(false)
  end

  it "keeps recent reports however many there are" do
    recent = report(created_at: 1.day.ago)

    described_class.perform_now

    expect(HealthReport.exists?(recent.id)).to be(true)
  end

  # Age alone is not enough: a provider checked once a year ago should still
  # show that check rather than nothing at all.
  it "keeps the newest reports even when they are old" do
    oldest = report(created_at: 200.days.ago)

    described_class.perform_now

    expect(HealthReport.exists?(oldest.id)).to be(true)
  end

  it "prunes every provider, keeping each one's newest reports" do
    stub_const("#{described_class}::KEEP", 1)
    other = create(:inference_provider)
    oldest = report(created_at: 300.days.ago, subject: other)
    newest = report(created_at: 200.days.ago, subject: other)

    described_class.perform_now

    expect(HealthReport.exists?(oldest.id)).to be(false)
    expect(HealthReport.exists?(newest.id)).to be(true)
  end

  it "counts the reports of each provider on their own" do
    stub_const("#{described_class}::KEEP", 1)
    older_here = report(created_at: 300.days.ago)
    newer_elsewhere = report(created_at: 200.days.ago, subject: create(:inference_provider))

    described_class.perform_now

    expect(HealthReport.exists?(older_here.id)).to be(true)
    expect(HealthReport.exists?(newer_elsewhere.id)).to be(true)
  end

  it "leaves other subjects' reports alone" do
    storage = create(:nextcloud_storage)
    foreign = report(created_at: 200.days.ago, subject: storage)

    described_class.perform_now

    expect(HealthReport.exists?(foreign.id)).to be(true)
  end
end
