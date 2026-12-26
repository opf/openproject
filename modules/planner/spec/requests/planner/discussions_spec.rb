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

RSpec.describe "Discussions about the text of a work package",
               :skip_csrf, type: :rails_request, with_flag: { planner: true } do
  let!(:status) { create(:default_status) }
  let!(:closed_status) { create(:closed_status) }
  let!(:priority) { create(:default_priority) }
  let(:permissions) { %i[view_work_packages add_work_package_comments] }
  let(:team_project) { create(:project) }
  let(:work_package) { create(:work_package, project: team_project, description: "The launch date is missing.") }
  let(:author) { create(:user, firstname: "Kim", member_with_permissions: { team_project => permissions }) }
  let!(:colleague) { create(:user, firstname: "Rosanna", member_with_permissions: { team_project => permissions }) }
  let(:reader) { create(:user, member_with_permissions: { team_project => %i[view_work_packages] }) }
  let(:text_anchor) { { place: "description", quote: "launch date", prefix: "The", suffix: "ismissing.", position: 3 } }
  let(:headers) { { "Accept" => "text/vnd.turbo-stream.html" } }
  let(:discussion) { Planner::Discussion.last }

  current_user { author }

  def mention(user)
    %(<mention class="mention" data-id="#{user.id}" data-type="user" data-text="@#{user.name}">@#{user.name}</mention>)
  end

  def start(message = "When is it?", **)
    post planner_discussions_path,
         params: { work_package_id: work_package.id, discussion: { message:, text_anchor:, ** } }, headers:
  end

  def write(message) = post(comment_planner_discussion_path(discussion), params: { message: }, headers:)

  def listed
    get planner_discussions_path(work_package_id: work_package.id)
    response.parsed_body["discussions"]
  end

  def texts = discussion.messages.reload.map(&:text)

  describe "starting one" do
    it "is seen by everybody who sees the work package, and changes nothing there", :aggregate_failures do
      expect { start }.not_to change { work_package.reload.attributes }

      expect(discussion).to have_attributes(user: author, title: "When is it?", restricted: false)
      expect(Planner::TaskLink.count).to eq(0)
      expect(response.body).to include("op-dispatched:planner-discussions-changed")

      [colleague, reader].each do |other|
        login_as other
        expect(listed).to contain_exactly(a_hash_including("id" => discussion.id.to_s, "kind" => "thread",
                                                           "title" => "When is it?", "restricted" => false,
                                                           "quote" => "launch date", "journalId" => nil))
      end
    end

    it "is named after the first message, as plain text of up to 80 characters", :aggregate_failures do
      start("Ask **Maya** when the launch is, and whether the press team has been told about the new date yet")

      expect(discussion.title).to eq("Ask Maya when the launch is, and whether the press team has been told about...")
    end

    it "needs a text and a message", :aggregate_failures do
      start(" ")
      expect(response).to have_http_status(:unprocessable_entity)
      start("Hi", text_anchor: text_anchor.merge(quote: ""))
      expect(response.body).to include("A thread can&#39;t be started on the selected text.")
      expect(Planner::Discussion.count).to eq(0)
    end

    it "is limited to private ones for those who may not comment", :aggregate_failures do
      login_as reader

      start
      expect(response.body).to include("You are not allowed to comment here.")
      expect(Planner::Discussion.count).to eq(0)

      start(restricted: "1")
      expect(discussion).to be_restricted
    end

    it "can add it to the own to-dos at once", :aggregate_failures do
      start(pin: "1")

      expect(Planner::TaskLink.sole).to have_attributes(user: author, discussion:, work_package:)
      expect(Planner::TaskLink.sole.task.subject).to eq("When is it?")
    end

    it "is not possible on to-dos themselves" do
      start(pin: "1")
      todo = Planner::TaskLink.sole.task

      get planner_discussions_path(work_package_id: todo.id)
      expect(response).to have_http_status(:not_found)
    end

    it "takes images, which those who see it can open", :aggregate_failures do
      image = create(:attachment, container: nil, author:, filename: "sketch.png")
      start("![sketch.png](/api/v3/attachments/#{image.id}/content)", restricted: "1")

      expect(discussion.title).to eq("sketch.png")
      expect(image.reload.container).to eq(discussion.messages.sole)
      expect(image).not_to be_visible(colleague)
      expect(image).not_to be_visible(create(:admin))

      discussion.update!(restricted: false)
      expect(image.reload).to be_visible(colleague)
    end
  end

  describe "an existing one" do
    before { start }

    it "can be pinned although nobody could create work packages before", :aggregate_failures do
      expect(author).not_to be_allowed_in_any_project(:add_work_packages)

      post(pin_planner_discussion_path(discussion), headers:)
      expect(response).to have_http_status(:ok)
      expect(Planner::TaskLink.where(user: author, discussion:).count).to eq(1)
    end

    it "takes messages of others", :aggregate_failures do
      login_as colleague
      write("On **Monday**")

      expect(response.body).to include("<strong>Monday</strong>")
      get planner_discussion_path(discussion)
      expect(response.body).to include("When is it?").and include("<strong>Monday</strong>").and include("Visible to everyone")
      expect(discussion.messages.last.user).to eq(colleague)

      preview = Capybara.string(listed.first["preview"])
      expect(preview).to have_text("On Monday").and have_text("2 messages")
      expect(preview).to have_no_css("em")

      write(" ")
      expect(texts.size).to eq(2)
    end

    it "is only read by those who may not comment", :aggregate_failures do
      login_as reader

      get planner_discussion_path(discussion)
      expect(response.body).to include("When is it?")
      expect(response.body).not_to include("planner-discussion-send")
      expect(response.body).not_to include("planner-discussion-toggle")

      write("Hi")
      expect(texts.size).to eq(1)
      patch(resolve_planner_discussion_path(discussion, done: true), headers:)
      expect(response).to have_http_status(:forbidden)
    end

    it "can be resolved, and reopened, by those who take part", :aggregate_failures do
      login_as colleague
      patch(resolve_planner_discussion_path(discussion, done: true), headers:)
      expect(discussion.reload).to be_resolved
      expect(response.body).to include("Thread resolved").and include(resolve_planner_discussion_path(discussion, done: false))

      patch(resolve_planner_discussion_path(discussion, done: false), headers:)
      expect(discussion.reload).not_to be_resolved
      expect(response.body).not_to include("Thread resolved")
    end

    it "is deleted by its author, or those who may edit comments of others", :aggregate_failures do
      login_as colleague
      delete(planner_discussion_path(discussion), headers:)
      expect(response).to have_http_status(:forbidden)

      login_as create(:admin)
      delete(planner_discussion_path(discussion), headers:)
      expect(Planner::Discussion.count).to eq(0)
    end

    it "can be added to the to-dos of everybody, independently", :aggregate_failures do
      [author, colleague].each do |user|
        login_as user
        2.times { post(pin_planner_discussion_path(discussion), headers:) }
        expect(response.body).to include("Remove from my to-dos")
      end
      links = Planner::TaskLink.order(:id)
      expect(links.map(&:user)).to eq([author, colleague])

      own = User.execute_as(colleague) { links.last.task }
      User.execute_as(colleague) { Planner::CompleteTaskService.new(user: colleague, work_package: own).call(done: true) }
      expect(discussion.reload).not_to be_resolved
      expect(User.execute_as(author) { links.first.task.reload }).not_to be_closed

      post(pin_planner_discussion_path(discussion), headers:)
      expect(own.reload).not_to be_closed

      delete(pin_planner_discussion_path(discussion), headers:)
      expect(Planner::TaskLink.pluck(:user_id)).to eq([author.id])
    end

    it "keeps the to-dos when it is deleted" do
      post(pin_planner_discussion_path(discussion), headers:)
      delete(planner_discussion_path(discussion), headers:)

      expect(Planner::TaskLink.sole).to have_attributes(discussion: nil, work_package:)
    end

    it "follows its text when others edit that, but not out of it", :aggregate_failures do
      login_as colleague
      work_package.update_column(:description, "The new launch day is missing.")
      moved = { quote: "launch day", prefix: "Thenew", suffix: "ismissing.", position: 6 }

      patch(planner_discussion_path(discussion), params: { discussion: { text_anchor: moved } }, headers:)
      expect(discussion.text_anchor.reload).to have_attributes(quote: "launch day", position: 6, changed_since?: false)

      moved[:quote] = "nonsense"
      patch(planner_discussion_path(discussion), params: { discussion: { text_anchor: moved } }, headers:)
      expect(response).to have_http_status(:unprocessable_entity)
      expect(discussion.text_anchor.reload.quote).to eq("launch day")
    end

    it "is quoted in the to-dos, noting when the text has changed", :aggregate_failures do
      post(pin_planner_discussion_path(discussion), headers:)
      get planner_path
      expect(page).to have_test_selector("planner-quote", text: "“launch date”")

      work_package.update_column(:description, "All dates are set.")
      get planner_path
      expect(page).to have_test_selector("planner-quote", text: "Text has changed")

      Member.where(principal: author, project: team_project).destroy_all
      get planner_path
      expect(page).not_to have_test_selector("planner-quote")
      get planner_discussion_path(discussion)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "in an internal comment", with_ee: %i[internal_comments] do
    let(:team_project) { create(:project, enabled_internal_comments: true) }
    let(:permissions) { %i[view_work_packages add_work_package_comments view_internal_comments add_internal_comments] }
    let(:journal) { work_package.journals.last.tap { it.update_columns(notes: "The budget", internal: true) } }
    let(:text_anchor) { { place: "comment", journal_id: journal.id, quote: "budget", position: 3 } }

    before { start("How much? #{mention(reader)}") }

    it "stays between those who see the comment", :aggregate_failures do
      expect(listed.size).to eq(1)
      login_as reader
      expect(listed).to eq([])
      expect(Notification.where(recipient: reader)).to be_empty

      login_as author
      get mentionables_planner_discussions_path(work_package_id: work_package.id, journal_id: journal.id, query: "")
      expect(response.parsed_body.pluck("id")).to eq([colleague.id])
    end
  end

  describe "notifications" do
    before { colleague.pref.update!(immediate_reminders: { mentioned: true }) }

    it "reach those mentioned, by mail as well, and lead to the text", :aggregate_failures do
      perform_enqueued_jobs { start("Hi #{mention(colleague)}, when is it?") }

      notification = Notification.find_by!(recipient: colleague)
      expect(notification).to have_attributes(reason: "mentioned", resource: work_package, actor: author, read_ian: false)
      mail = ActionMailer::Base.deliveries.sole
      expect(mail.to).to eq([colleague.mail])
      expect(mail.html_part.body.to_s).to include("when is it?").and include("planner_discussion=#{discussion.id}")

      login_as colleague
      get "/api/v3/notifications"
      expect(response.body).to be_json_eql("Hi #{colleague.name}, when is it?".to_json)
                                 .at_path("_embedded/elements/0/_embedded/details/0/value")
      get details_notifications_path(work_package, "activity")
      expect(response).to redirect_to(details_notifications_path(work_package, "overview", planner_discussion: discussion.id))

      notification.update!(read_ian: true)
      get details_notifications_path(work_package, "activity")
      expect(response).to have_http_status(:ok)
    end

    it "reach those who took part, but not whoever wrote the message", :aggregate_failures do
      start
      expect(Notification.count).to eq(0)

      login_as colleague
      write("On Monday")
      expect(Notification.pluck(:recipient_id, :reason)).to eq([[author.id, "watched"]])
    end

    it "respect the settings of the recipient" do
      colleague.notification_settings.update_all(mentioned: false)
      start(mention(colleague))

      expect(Notification.count).to eq(0)
    end
  end

  it "belongs to the deleted user when its author is deleted, unless nobody else saw it", :aggregate_failures do
    start
    start("Note to self", restricted: "1")
    perform_enqueued_jobs { Principals::DeleteJob.perform_now(author) }

    expect(Planner::Discussion.sole).to have_attributes(title: "When is it?", user: DeletedUser.first)
    expect(Planner::Discussion.sole.messages.sole.user).to eq(DeletedUser.first)
  end

  it "goes away with the work package, including images", :aggregate_failures do
    image = create(:attachment, container: nil, author:)
    start("![](/api/v3/attachments/#{image.id}/content)")
    work_package.reload.destroy!

    expect(Planner::Discussion.count).to eq(0)
    expect(Attachment.exists?(image.id)).to be(false)
  end

  it "does not create a space for merely looking at a work package" do
    expect(listed).to eq([])
    expect(Project.personal_workspaces).to be_empty
  end

  it "is not available without the planner flag", :aggregate_failures, with_flag: { planner: false } do
    get planner_discussions_path(work_package_id: work_package.id)
    expect(response).to have_http_status(:not_found)

    get home_path
    expect(response.body).not_to include("planner--discussions")
  end
end
