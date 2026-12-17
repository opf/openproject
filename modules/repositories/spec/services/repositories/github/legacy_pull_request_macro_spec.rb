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

RSpec.describe Repositories::Github::LegacyPullRequestMacro do
  include OpenProject::TextFormatting

  subject { format_text(input) }

  let(:input) do
    '<macro class="github_pull_request op-angular-component" data-pull-request-id="123" ' \
      'data-pull-request-state="&quot;merged&quot;"></macro>'
  end

  it "renders a placeholder explaining that the pull request is no longer available" do
    expect(subject).to be_html_eql(
      '<p class="op-uc-p"><macro class="macro-unavailable" data-macro-name="github_pull_request">' \
      "This comment referred to a GitHub pull request whose details are no longer available.</macro></p>"
    )
  end
end
