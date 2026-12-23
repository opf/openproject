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

RSpec.describe Import::JiraCustomField::OptionSets do
  let(:abc_bug) { ["ABC", 1, "10"] }
  let(:abc_story) { ["ABC", 1, "11"] }
  let(:abc_task) { ["ABC", 1, "12"] }
  let(:xyz_bug) { ["XYZ", 2, "10"] }
  let(:abc_epic) { ["ABC", 1, "13"] }
  let(:xyz_story) { ["XYZ", 2, "11"] }

  def group(projects, issuetypes, *labels)
    { "projects" => projects, "issuetypes" => issuetypes, "allowedValues" => labels.map { { "value" => it } } }
  end

  def option_sets(context_groups, scopes, used_options: [])
    described_class.new(context_groups:, used_options:, scopes:).to_a
  end

  def labels_by_project(option_set)
    option_set.allowed_values_by_project.transform_values { it.pluck("value") }
  end

  it "keeps one option set if all projects and issue types share the options" do
    sets = option_sets([group(%w[ABC XYZ], %w[10 11], "Low", "High")], [abc_bug, abc_story, xyz_bug])

    expect(sets.size).to eq(1)
    expect(sets.first).to have_attributes(issuetype_ids: nil)
  end

  it "keeps one option set if the options only differ between projects" do
    sets = option_sets([group(%w[ABC], %w[10 11], "Low", "High"), group(%w[XYZ], %w[10], "Low", "Critical")],
                       [abc_bug, abc_story, xyz_bug])

    expect(sets.size).to eq(1)
    expect(sets.first).to have_attributes(issuetype_ids: nil)
    expect(sets.first.allowed_values.pluck("value")).to eq(%w[Low High Critical])
    expect(labels_by_project(sets.first)).to eq(1 => %w[Low High], 2 => %w[Low Critical])
  end

  it "splits off an issue type if its options differ within a project" do
    sets = option_sets([group(%w[ABC], %w[10 12], "Low", "High"), group(%w[ABC], %w[11], "Minor"),
                        group(%w[XYZ], %w[10 11], "Critical")],
                       [abc_bug, abc_story, abc_task, xyz_bug, xyz_story])

    expect(sets.map { [it.issuetype_ids, it.exception_issuetype_id] }).to eq([[%w[10 12], nil], [%w[11], "11"]])
    expect(sets.map { labels_by_project(it) }).to eq([{ 1 => %w[Low High], 2 => %w[Critical] },
                                                      { 1 => %w[Minor], 2 => %w[Critical] }])
  end

  it "gives each issue type with other options its own set, even if they share these options" do
    sets = option_sets([group(%w[ABC], %w[10 11 12], "Low"), group(%w[ABC], %w[13 14], "Minor")],
                       [abc_bug, abc_story, abc_task, abc_epic, ["ABC", 1, "14"]])

    expect(sets.map { [it.issuetype_ids, it.exception_issuetype_id] })
      .to eq([[%w[10 11 12], nil], [%w[13], "13"], [%w[14], "14"]])
  end

  it "uses the options most issue types share as the default, regardless of the order" do
    sets = option_sets([group(%w[ABC], %w[10], "Minor"), group(%w[ABC], %w[11 12], "Low")], [abc_bug, abc_story, abc_task])

    expect(sets.map { [it.issuetype_ids, it.exception_issuetype_id] }).to eq([[%w[11 12], nil], [%w[10], "10"]])
  end

  it "adds options only issues hold to their project and issue type" do
    used_options = [[{ "value" => "Retired" }, [abc_story]], [{ "value" => "low" }, [abc_bug]]]
    sets = option_sets([group(%w[ABC], %w[10], "Low"), group(%w[ABC], %w[11], "Minor")], [abc_bug, abc_story], used_options:)

    expect(sets.map { labels_by_project(it) }).to eq([{ 1 => %w[Low] }, { 1 => %w[Minor Retired] }])
  end

  it "does not split for an issue type Jira reports no options for" do
    sets = option_sets([group(%w[ABC], %w[10], "Low")], [abc_bug, abc_story],
                       used_options: [[{ "value" => "High" }, [abc_story]]])

    expect(sets.map { labels_by_project(it) }).to eq([{ 1 => %w[Low High] }])
  end

  it "does not offer the options of other projects if Jira reports none for a project" do
    sets = option_sets([group(%w[ABC], %w[10], "Low")], [abc_bug, xyz_bug],
                       used_options: [[{ "value" => "High" }, [xyz_bug]]])

    expect(labels_by_project(sets.first)).to eq(1 => %w[Low], 2 => %w[High])
  end

  it "merges the children of cascading options, including those only issues hold" do
    animals = { "value" => "Animals", "children" => [{ "value" => "Cat" }] }
    sets = option_sets([group(%w[ABC], %w[10]).merge("allowedValues" => [animals])], [abc_bug],
                       used_options: [[{ "value" => "Animals", "child" => { "value" => "Dog" } }, [abc_bug]]])

    expect(sets.first.allowed_values.sole["children"].pluck("value")).to eq(%w[Cat Dog])
  end
end
