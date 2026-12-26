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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"

RSpec.describe "Private discussions, shared by mentioning people",
               :skip_csrf, type: :rails_request, with_ee: %i[work_package_sharing], with_flag: { planner: true } do
  let!(:status) { create(:default_status) }
  let!(:priority) { create(:default_priority) }
  let(:permissions) { { team_project => %i[view_work_packages add_work_package_comments edit_work_package_comments] } }
  let(:team_project) { create(:project) }
  let(:work_package) { create(:work_package, project: team_project, description: "The launch date is missing.") }
  let(:author) { create(:user, firstname: "Kim", member_with_permissions: permissions) }
  let!(:colleague) { create(:user, firstname: "Rosanna", member_with_permissions: permissions) }
  let!(:outsider) do
    other_project = create(:project, members: { author => create(:project_role) })
    create(:user, firstname: "Olli", member_with_permissions: { other_project => %i[view_work_packages] })
  end
  let(:headers) { { "Accept" => "text/vnd.turbo-stream.html" } }
  let(:discussion) { Planner::Discussion.last }

  current_user { author }

  def mention(user)
    %(<mention class="mention" data-id="#{user.id}" data-type="user" data-text="@#{user.name}">@#{user.name}</mention>)
  end

  def start(message)
    text_anchor = { place: "description", quote: "launch date", prefix: "The", suffix: "ismissing.", position: 3 }
    post planner_discussions_path,
         params: { work_package_id: work_package.id, discussion: { message:, text_anchor:, restricted: "1" } }, headers:
  end

  def write(message) = post(comment_planner_discussion_path(discussion), params: { message: }, headers:)

  def listed_ids
    get planner_discussions_path(work_package_id: work_package.id)
    response.parsed_body["discussions"].pluck("id")
  end

  def participants = discussion.participants.reload.to_a

  def texts = discussion.messages.reload.map(&:text)

  %i[user admin].each do |kind|
    it "stays hidden from any other #{kind}", :aggregate_failures do
      start("Who knows the date?")
      login_as create(kind, member_with_permissions: permissions)

      expect(listed_ids).to eq([])
      get planner_discussion_path(discussion)
      expect(response).to have_http_status(:not_found)
      write("Hi")
      expect(response).to have_http_status(:not_found)
      post(pin_planner_discussion_path(discussion), headers:)
      expect(response).to have_http_status(:not_found)
      get planner_work_package_todos_path(work_package)
      expect(response.body).not_to include("Who knows")
    end
  end

  it "offers those who can see the work package", :aggregate_failures do
    params = { work_package_id: work_package.id, restricted: true }
    get mentionables_planner_discussions_path(**params, query: "")
    expect(response.parsed_body).to eq([{ "id" => colleague.id, "name" => colleague.name }])

    get mentionables_planner_discussions_path(**params, query: "Olli")
    expect(response.parsed_body).to eq([])
  end

  it "is neither started nor shared when mentioning somebody without access", :aggregate_failures do
    start("Hi #{mention(outsider)}")

    expect(response).to have_http_status(:unprocessable_entity)
    expect(Planner::Discussion.count).to eq(0)

    start("Who knows the date?")
    expect { write("#{mention(outsider)} do you?") }.not_to change { [participants, texts] }
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it "is shared along with the message, once", :aggregate_failures do
    start("Who knows the date?")

    expect { write("#{mention(colleague)} do you?") }.to change { participants }.from([]).to([colleague])
    expect(response.body).to include("Shared with #{colleague.name}")
    expect { write("#{mention(colleague)} please") }.not_to change { participants }
    expect(texts.size).to eq(3)
    expect(Notification.distinct.pluck(:recipient_id, :reason)).to eq([[colleague.id, "mentioned"]])
  end

  it "is not shared without the Enterprise add-on, but keeps the message", :aggregate_failures, with_ee: [] do
    start("#{mention(colleague)} do you know?")

    expect(participants).to eq([])
    expect(texts.size).to eq(1)
    expect(Notification.count).to eq(0)
    get mentionables_planner_discussions_path(work_package_id: work_package.id, restricted: true, query: "")
    expect(response.parsed_body).to eq([])
    get mentionables_planner_discussions_path(work_package_id: work_package.id, query: "")
    expect(response.parsed_body.pluck("id")).to eq([colleague.id])
  end

  describe "for those it is shared with" do
    before do
      start("#{mention(colleague)} when is it?")
      login_as colleague
    end

    it "takes messages and can become a to-do of theirs", :aggregate_failures do
      get planner_discussion_path(discussion)
      expect(response.body).to include("Shared by #{author.name}")
      expect(response.body).not_to include("planner-discussion-toggle")
      expect(response.body).not_to include("planner-discussion-delete")

      write("On Monday")
      expect(texts.last).to eq("On Monday")
      expect(Notification.where(recipient: author).pluck(:reason)).to eq(["watched"])

      post(pin_planner_discussion_path(discussion), headers:)
      expect(Planner::TaskLink.sole.user).to eq(colleague)
    end

    it "leaves resolving, deleting and sharing to its author", :aggregate_failures do
      patch(resolve_planner_discussion_path(discussion, done: true), headers:)
      expect(response).to have_http_status(:forbidden)
      delete(planner_discussion_path(discussion), headers:)
      expect(response).to have_http_status(:forbidden)
      delete(share_planner_discussion_path(discussion, user_id: colleague.id), headers:)
      expect(response).to have_http_status(:forbidden)

      third = create(:user, member_with_permissions: permissions)
      get mentionables_planner_discussions_path(id: discussion.id, query: "")
      expect(response.parsed_body.pluck("id")).to eq([author.id])
      write("#{mention(third)} look")
      expect(participants).to eq([colleague])
      expect(Notification.where(recipient: third)).to be_empty
    end

    it "ends when its author stops sharing", :aggregate_failures do
      login_as author
      delete(share_planner_discussion_path(discussion, user_id: colleague.id), headers:)
      expect(response.body).to include("Only you can see this.")

      login_as colleague
      expect(listed_ids).to eq([])
    end

    it "ends with access to the work package" do
      Member.where(principal: colleague, project: team_project).destroy_all

      get planner_discussion_path(discussion)
      expect(response).to have_http_status(:not_found)
    end
  end
end
