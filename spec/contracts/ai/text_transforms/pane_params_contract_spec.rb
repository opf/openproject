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

RSpec.describe AI::TextTransforms::PaneParamsContract do
  let(:valid) { { request_id: SecureRandom.uuid, scope: "document" } }

  def errors_for(params)
    described_class.new.call(valid.merge(params)).errors
  end

  it "accepts a request id and a scope without a context" do
    expect(errors_for({})).to be_empty
  end

  {
    "a work package" => { work_package_id: "7" },
    "a project and a type" => { project_id: "1", type_id: "2" },
    "blank context ids" => { work_package_id: "", project_id: "1", type_id: "2" },
    "an action and input" => { action_id: "3", input: "Text" },
    "a retry" => { retry_of: SecureRandom.uuid },
    "a poll position and state" => { after: "0", state: "done" },
    "an instruction and input" => { instruction: "Shorten this.", input: "Text" },
    "an instruction for a rerun" => { instruction: "Shorten this.", rerun_of: SecureRandom.uuid },
    "a composing state" => { state: "composing" },
    "the comments of a work package" => { work_package_id: "7", area: "comments" }
  }.each do |description, params|
    it "accepts #{description}" do
      expect(errors_for(params)).to be_empty
    end
  end

  {
    "a request id that is not a UUID" => [{ request_id: "pane-1" }, :request_id, "must be a UUID (version 4)."],
    "a missing request id" => [{ request_id: nil }, :request_id, "must be filled."],
    "an unknown scope" => [{ scope: "page" }, :scope, "must be one of: document, selection."],
    "a non-numeric action id" => [{ action_id: "fix" }, :action_id, "must be an integer."],
    "an unknown state" =>
      [{ state: "paused" }, :state, "must be one of: composing, generating, done, failed, stopped, cancelled."],
    "a work package together with a project" =>
      [{ work_package_id: "7", project_id: "1", type_id: "2" }, :project_id, "must not be combined with a work package."],
    "a project without a type" => [{ project_id: "1" }, :type_id, "must be given together with a project."],
    "a type without a project" => [{ type_id: "2" }, :type_id, "must be given together with a project."],
    "a retry together with an action" =>
      [{ retry_of: SecureRandom.uuid, action_id: "3" }, :retry_of, "must not be combined with an action, input or instruction."],
    "a retry together with an instruction" =>
      [{ retry_of: SecureRandom.uuid, instruction: "Shorten." }, :retry_of,
       "must not be combined with an action, input or instruction."],
    "a blank instruction" => [{ instruction: "" }, :instruction, "must not be blank."],
    "a whitespace instruction" => [{ instruction: "  " }, :instruction, "must not be blank."],
    "an instruction together with an action" =>
      [{ instruction: "Shorten.", action_id: "3" }, :instruction, "must not be combined with an action."],
    "a rerun without an instruction" =>
      [{ rerun_of: SecureRandom.uuid }, :rerun_of, "must be given together with an instruction."],
    "a rerun together with input" =>
      [{ rerun_of: SecureRandom.uuid, instruction: "Shorten.", input: "Text" }, :rerun_of,
       "must not be combined with an input."],
    "an unknown area" => [{ work_package_id: "7", area: "wiki" }, :area, "must be one of: comments."],
    "an area without a work package" => [{ area: "comments" }, :area, "must be given together with a work package."],
    "a rerun that is not a UUID" => [{ rerun_of: "run-1", instruction: "Shorten." }, :rerun_of, "must be a UUID (version 4)."],
    "a retry that is not a UUID" => [{ retry_of: "run-1" }, :retry_of, "must be a UUID (version 4)."]
  }.each do |description, (params, key, message)|
    it "rejects #{description}" do
      expect(errors_for(params)[key]).to contain_exactly(message)
    end
  end

  it "rejects input over the maximum length of a run" do
    input = "x" * (AI::TextTransformRun::MAX_INPUT_LENGTH + 1)

    expect(errors_for(input:)[:input]).to be_present
  end

  it "rejects an instruction over the maximum length of a run" do
    instruction = "x" * (AI::TextTransformRun::MAX_INSTRUCTION_LENGTH + 1)

    expect(errors_for(instruction:)[:instruction]).to be_present
  end
end
