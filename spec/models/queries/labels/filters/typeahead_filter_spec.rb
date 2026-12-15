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

RSpec.describe Queries::Labels::Filters::TypeaheadFilter do
  include_context "filter tests"
  let(:values) { ["app"] }
  let(:model) { Label }
  let(:operator) { "**" }

  it_behaves_like "basic query filter" do
    let(:class_key) { :typeahead }
    let(:human_name) { I18n.t("label_search") }
    let(:type) { :search }
    let(:model) { Label }
  end

  describe "#apply_to" do
    it "matches the label name case-insensitively" do
      expected = model.where("labels.name ILIKE '%app%'")

      expect(instance.apply_to(model).to_sql).to eql expected.to_sql
    end
  end
end
