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

require "rails_helper"

RSpec.describe JobConcurrency do
  let(:job_class) do
    Class.new(ApplicationJob) do
      include JobConcurrency

      def self.name
        "JobConcurrencyTestJob"
      end

      good_job_concurrency_rule(total_limit: 1, label: name)

      def perform; end
    end
  end

  let(:concurrency_key) { job_class.name }
  let(:good_job_concurrency_rule) { job_class.good_job_concurrency_rules.first }

  describe "#check_concurrency" do
    let(:job_instance) { job_class.new }

    it "counts all unfinished jobs including ones currently performing" do
      allow(good_job_concurrency_rule).to receive(:evaluate).and_return(:limit)
      expect { job_instance.check_concurrency(&it) }.to yield_control
    end

    it "does not yield when below the limit" do
      allow(good_job_concurrency_rule).to receive(:evaluate).and_return(nil)
      expect { job_instance.check_concurrency(&it) }.not_to yield_control
    end
  end
end
