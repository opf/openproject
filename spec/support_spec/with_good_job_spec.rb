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

RSpec.describe "GoodJob spec helpers", order: :defined do # rubocop:disable RSpec/DescribeClass
  {
    with_good_job: Exports::CleanupOutdatedJob,
    with_good_job_batches: SendCopyProjectStatusEmailJob
  }.each do |helper, job_class|
    describe helper.to_s do
      it "runs the given jobs on GoodJob", helper => [job_class] do
        expect(job_class.queue_adapter).to be_a(GoodJob::Adapter)
      end

      it "lets the jobs follow the test adapter of their parent afterwards" do
        test_adapter = ActiveJob::QueueAdapters::TestAdapter.new
        original_test_adapter = ActiveJob::Base._test_adapter
        ActiveJob::Base.enable_test_adapter(test_adapter)

        expect(job_class.queue_adapter).to be(test_adapter)
      ensure
        ActiveJob::Base.enable_test_adapter(original_test_adapter)
      end
    end
  end
end
