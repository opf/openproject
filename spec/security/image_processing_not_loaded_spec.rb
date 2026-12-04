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

# Regression guard against loading image_processing, which carries two unfixed
# RCE advisories in the 1.x line that carrierwave 2.x pins us to:
# https://github.com/janko/image_processing/security/advisories/GHSA-jm85-wxjw-3vv5
# https://github.com/janko/image_processing/security/advisories/GHSA-v99p-m5vm-fqqc
# We never call the gem ourselves. The only thing that pulls it in is the Active
# Storage engine, which requires it while resolving a variant transformer unless
# the variant processor is :disabled.

require "spec_helper"

RSpec.describe "image_processing" do # rubocop:disable RSpec/DescribeClass
  it "is not loaded" do
    loaded = $LOADED_FEATURES.grep(%r{/image_processing[-/]})

    expect(loaded).to be_empty,
                      "image_processing was loaded into the application: #{loaded.join(', ')}. " \
                      "Both advisories require user input reaching ImageProcessing, so this is not " \
                      "exploitable by itself, but nothing here should be loading the gem at all."
  end

  it "does not define the ImageProcessing constant" do
    expect(Object.const_defined?(:ImageProcessing)).to be(false)
  end

  it "has no Active Storage variant processor that would require it" do
    expect(Rails.application.config.active_storage.variant_processor).to eq(:disabled)
  end
end
