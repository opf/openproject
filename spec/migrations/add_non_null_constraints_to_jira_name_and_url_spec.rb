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
require Rails.root.join("db/migrate/20261202133601_add_non_null_constraints_to_jira_name_and_url.rb")

RSpec.describe AddNonNullConstraintsToJiraNameAndUrl, type: :model do
  before { described_class.migrate(:down) }
  after { described_class.migrate(:up) }

  subject(:migrate) { described_class.migrate(:up) }

  it "keeps records with present name and url untouched" do
    jira = create(:jira, name: "Some Jira", url: "https://jira.example.com")

    migrate

    expect(jira.reload).to have_attributes(name: "Some Jira", url: "https://jira.example.com")
  end

  it "falls back to the url for blank names" do
    without_name = create(:jira, url: "https://jira-one.example.com")
    blank_name = create(:jira, url: "https://jira-two.example.com")
    without_name.update_columns(name: nil)
    blank_name.update_columns(name: "  ")

    migrate

    expect(without_name.reload).to have_attributes(name: "https://jira-one.example.com", url: "https://jira-one.example.com")
    expect(blank_name.reload).to have_attributes(name: "https://jira-two.example.com", url: "https://jira-two.example.com")
  end

  it "sets a placeholder url for missing urls" do
    without_url = create(:jira, name: "No URL")
    blank_url = create(:jira, name: "Blank URL")
    without_url.update_columns(url: nil)
    blank_url.update_columns(url: "")

    migrate

    expect(without_url.reload).to have_attributes(name: "No URL", url: "https://jira.invalid")
    expect(blank_url.reload).to have_attributes(name: "Blank URL", url: "https://jira.invalid")
  end

  it "sets the placeholder url for url and name if both are missing" do
    jira = create(:jira)
    jira.update_columns(name: nil, url: nil)

    migrate

    expect(jira.reload).to have_attributes(name: "https://jira.invalid", url: "https://jira.invalid")
  end

  it "makes name and url non-nullable" do
    migrate

    columns = Import::Jira.connection.columns(:jiras).index_by(&:name)
    expect(columns.values_at("name", "url").map(&:null)).to all(be(false))
  end
end
