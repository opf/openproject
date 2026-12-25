# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Sharing to-dos by mentioning people",
               :skip_csrf, type: :rails_request, with_ee: %i[work_package_sharing], with_flag: { planner: true } do
  let!(:status) { create(:default_status) }
  let!(:closed_status) { create(:closed_status) }
  let!(:priority) { create(:default_priority) }
  let!(:commenter_role) { create(:comment_work_package_role) }
  let(:team_project) { create(:project) }
  let(:work_package) { create(:work_package, project: team_project, description: "The launch date is missing.") }
  let(:owner) { create(:user, firstname: "Kim", member_with_permissions: { team_project => %i[view_work_packages] }) }
  let!(:colleague) { create(:user, firstname: "Rosanna", member_with_permissions: { team_project => %i[view_work_packages] }) }
  let!(:outsider) do
    other_project = create(:project, members: { owner => create(:project_role) })
    create(:user, firstname: "Olli", member_with_permissions: { other_project => %i[view_work_packages] })
  end
  let(:headers) { { "Accept" => "text/vnd.turbo-stream.html" } }
  let(:link) { Planner::TaskLink.last }
  let(:todo) { link.task }
  let(:workspace) { todo.project }

  current_user { owner }

  def mention(user)
    %(<mention class="mention" data-id="#{user.id}" data-type="user" data-text="@#{user.name}">@#{user.name}</mention>)
  end

  def create_todo(message)
    text_anchor = { place: "description", quote: "launch date", prefix: "The", suffix: "ismissing.", position: 3 }
    post planner_tasks_path,
         params: { task: { work_package_id: work_package.id, message:, text_anchor: }, from_work_package: work_package.id },
         headers:
  end

  def write(message) = post(comment_planner_text_todo_path(todo), params: { message: }, headers:)

  def listed_ids
    get planner_text_todos_path(work_package_id: work_package.id)
    response.parsed_body.pluck("id")
  end

  def participants = Planner::Sharing.new(Planner::TaskLink.find(link.id)).participants

  def notes = todo.journals.reload.filter_map { it.notes.presence }

  it "offers those who can see the work package", :aggregate_failures do
    get mentionables_planner_text_todos_path(work_package_id: work_package.id, query: "")
    expect(response.parsed_body).to eq([{ "id" => colleague.id, "name" => colleague.name }])

    get mentionables_planner_text_todos_path(work_package_id: work_package.id, query: "Olli")
    expect(response.parsed_body).to eq([])
  end

  it "shares a new to-do with those its first message mentions", :aggregate_failures do
    create_todo("Hi #{mention(colleague)}, when is it?")

    expect(participants).to eq([owner, colleague])
    expect(todo.subject).to eq("Hi #{colleague.name}, when is it?")
    expect(todo.watcher_users).to contain_exactly(owner, colleague)
  end

  it "neither creates nor shares anything when mentioning somebody without access", :aggregate_failures do
    work_package

    expect { create_todo("Hi #{mention(outsider)}") }.not_to change(WorkPackage, :count)
    expect(response).to have_http_status(:unprocessable_entity)
    expect(Member.where(principal: outsider, entity_type: "WorkPackage")).to be_empty
  end

  it "takes images, and names a to-do without words after them", :aggregate_failures do
    image = create(:attachment, container: nil, author: owner, filename: "sketch.png")
    create_todo("![sketch.png](/api/v3/attachments/#{image.id}/content)")

    expect(todo.subject).to eq("sketch.png")
    expect(image.reload.container).to eq(todo.journals.last)
  end

  context "with a private to-do" do
    before { create_todo("Who knows the date?") }

    it "shares it along with the message, once", :aggregate_failures do
      expect { write("#{mention(colleague)} do you?") }.to change { participants }.from([owner]).to([owner, colleague])
      expect(response.body).to include("Shared with #{colleague.name}")

      expect { write("#{mention(colleague)} please") }.not_to change { participants }
      expect(notes.size).to eq(3)
    end

    it "keeps the message back when sharing fails", :aggregate_failures do
      expect { write("#{mention(outsider)} do you?") }.not_to change { [participants, notes] }
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "notifies those mentioned", :aggregate_failures do
      perform_enqueued_jobs { write("#{mention(colleague)} do you?") }

      expect(Notification.where(resource: todo).pluck(:recipient_id, :reason)).to eq([[colleague.id, "mentioned"]])
    end

    context "without the Enterprise add-on", with_ee: [] do
      it "does not share, but keeps the message", :aggregate_failures do
        write("#{mention(colleague)} do you?")

        expect(participants).to eq([owner])
        expect(notes.size).to eq(2)
        get mentionables_planner_text_todos_path(work_package_id: work_package.id, query: "")
        expect(response.parsed_body).to eq([])
      end
    end
  end

  %i[user admin].each do |kind|
    context "for a #{kind} it is shared with" do
      let!(:colleague) do
        create(kind, firstname: "Rosanna", member_with_permissions: { team_project => %i[view_work_packages] })
      end
      let(:other_todo) { create(:work_package, project: workspace, type: todo.type, author: owner, subject: "Buy a present") }

      before do
        create_todo("#{mention(colleague)} when is it?")
        other_todo
        login_as colleague
      end

      it "opens that to-do and takes messages", :aggregate_failures do
        expect(listed_ids).to eq([todo.id])

        get planner_text_todo_path(todo)
        expect(response.body).to include("Shared by #{owner.name}")
        expect(response.body).not_to include("planner-text-todo-toggle")
        expect(response.body).not_to include("planner-text-todo-delete")

        perform_enqueued_jobs { write("On Monday") }
        expect(notes.last).to eq("On Monday")
        expect(Notification.where(resource: todo, recipient: owner).pluck(:reason)).to eq(["watched"])
      end

      it "leaves changing and sharing it to the owner", :aggregate_failures do
        patch(planner_text_todo_path(todo), params: { done: true }, headers:)
        expect(response).to have_http_status(:forbidden)
        delete(share_planner_text_todo_path(todo, user_id: colleague.id), headers:)
        expect(response).to have_http_status(:forbidden)
        delete(planner_task_path(todo), headers:)
        expect(WorkPackage.exists?(todo.id)).to be(true)

        third = create(:user, member_with_permissions: { team_project => %i[view_work_packages] })
        get mentionables_planner_text_todos_path(id: todo.id, query: "")
        expect(response.parsed_body.pluck("id")).to eq([owner.id])
        write("#{mention(third)} look")
        expect(participants).to eq([owner, colleague])
      end

      it "reveals nothing else of the owner's space", :aggregate_failures do
        expect(WorkPackage.visible(colleague)).to include(todo)
        expect(WorkPackage.visible(colleague)).not_to include(other_todo)
        expect(Project.visible(colleague)).not_to include(workspace)
        expect(colleague).not_to be_allowed_in_project(:view_work_packages, workspace)

        get project_path(workspace)
        expect(response).to have_http_status(:not_found).or have_http_status(:forbidden)
        get work_package_path(other_todo)
        expect(response).to have_http_status(:not_found).or have_http_status(:forbidden)
      end

      it "learns who shared it, but not where it is", :aggregate_failures do
        perform_enqueued_jobs
        notification = Notification.find_by!(resource: todo, recipient: colleague)

        get "/api/v3/notifications"
        expect(response.body)
          .to be_json_eql({ href: "urn:openproject-org:api:v3:undisclosed", title: "Shared by #{owner.name}" }.to_json)
          .at_path("_embedded/elements/0/_links/project")

        get notifications_menu_path
        expect(response.body).not_to include(workspace.name)

        mail = DigestMailer.work_packages(colleague.id, [notification.id])
        expect(mail.html_part.body.to_s).to include("Shared by #{owner.name}")
        expect(mail.body.encoded).not_to include(workspace.name)
      end

      it "is led to the text", :aggregate_failures do
        get work_package_path(todo)
        expect(response).to redirect_to(work_package_path(work_package, "activity", planner_todo: todo.id))

        get details_notifications_path(todo, "activity")
        expect(response).to redirect_to(details_notifications_path(work_package, "overview", planner_todo: todo.id))
      end

      it "ends with access to the work package", :aggregate_failures do
        Member.where(principal: colleague, project: team_project).destroy_all
        if kind == :user
          get planner_text_todos_path(work_package_id: work_package.id)
          expect(response).to have_http_status(:not_found)
          get planner_text_todo_path(todo)
          expect(response).to have_http_status(:not_found)
        end
      end

      it "ends when the owner stops sharing", :aggregate_failures do
        login_as owner
        delete(share_planner_text_todo_path(todo, user_id: colleague.id), headers:)
        expect(response.body).to include("Only you can see this.")
        expect(participants).to eq([owner])

        login_as colleague
        expect(listed_ids).to eq([])
        expect(WorkPackage.visible(colleague)).not_to include(todo)
      end

      it "does not keep the space from being deleted along with its owner" do
        login_as create(:admin)
        perform_enqueued_jobs { Principals::DeleteJob.perform_now(owner) }

        expect(Project.exists?(workspace.id)).to be(false)
      end
    end
  end
end
