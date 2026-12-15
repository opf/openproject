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

RSpec.describe "AI text transform panes", :skip_csrf, type: :rails_request,
                                                      with_flag: { ai_text_actions: true } do
  shared_let(:type) { create(:type) }
  shared_let(:project) { create(:project, types: [type]) }
  shared_let(:work_package) { create(:work_package, project:, type:) }
  shared_let(:action) { create(:ai_text_action, label: "Fix grammar") }
  shared_let(:user) do
    create(:user, member_with_permissions: { project => %i[view_work_packages edit_work_packages add_work_packages] })
  end

  let(:request_id) { SecureRandom.uuid }
  let(:stream) { { "Accept" => "text/vnd.turbo-stream.html" } }
  let(:pane_params) { { request_id:, scope: "selection", work_package_id: work_package.id } }
  let(:start_params) { pane_params.merge(action_id: action.id, input: "Login page dont work.") }

  current_user { user }

  before do
    allow(AI::TextTransforms::Gateway).to receive(:build).and_return(AI::TextTransforms::FakeGateway.new)
  end

  def run_with_events(status, *events)
    create(:ai_text_transform_run, status, user:, action:).tap do |run|
      events.each.with_index(1) { |(kind, payload), seq| create(:ai_text_transform_run_event, run:, seq:, kind:, payload:) }
    end
  end

  describe "POST create" do
    it "starts a run and appends the pane to the body" do
      expect { post ai_text_transform_panes_path, params: start_params, headers: stream }
        .to have_enqueued_job(AI::TextTransformJob)

      expect(AI::TextTransformRun.sole).to have_attributes(user:, input: "Login page dont work.", status: "queued")
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('action="append"', 'targets="body"', 'id="ai-text-transforms-result-pane-component"',
                                       "Fix grammar", "Generating…", 'data-state="generating"',
                                       %(data-run="#{AI::TextTransformRun.sole.uuid}"), 'data-seq="0"')
    end

    it "starts a run for a new work package of a project and type" do
      post ai_text_transform_panes_path,
           params: start_params.except(:work_package_id).merge(project_id: project.id, type_id: type.id),
           headers: stream

      expect(response).to have_http_status(:ok)
      expect(AI::TextTransformRun.count).to eq(1)
    end

    it "repeats a run of the user's with its action and input" do
      failed = run_with_events(:failed, ["error", { "reason" => "upstream_error", "message" => "Failed." }])

      post ai_text_transform_panes_path, params: pane_params.merge(retry_of: failed.uuid), headers: stream

      retried = AI::TextTransformRun.where.not(id: failed.id).sole
      expect(retried).to have_attributes(action: failed.action, input: failed.input, status: "queued")
    end

    it "repeats a run for a new work package of a project and type" do
      failed = run_with_events(:failed, ["error", { "reason" => "upstream_error", "message" => "Failed." }])
      new_work_package = pane_params.except(:work_package_id).merge(project_id: project.id, type_id: type.id)

      post ai_text_transform_panes_path, params: new_work_package.merge(retry_of: failed.uuid), headers: stream

      expect(response).to have_http_status(:ok)
      expect(AI::TextTransformRun.where.not(id: failed.id).sole).to have_attributes(input: failed.input, status: "queued")
      expect(response.body).to include(%(name="project_id" value="#{project.id}"), %(name="type_id" value="#{type.id}"))
    end

    it "does not repeat a run that is still running" do
      running = run_with_events(:running)

      post ai_text_transform_panes_path, params: pane_params.merge(retry_of: running.uuid), headers: stream

      expect(response).to have_http_status(:not_found)
      expect(AI::TextTransformRun.count).to eq(1)
    end

    it "does not repeat another user's run" do
      other = create(:ai_text_transform_run, :failed)

      post ai_text_transform_panes_path, params: pane_params.merge(retry_of: other.uuid), headers: stream

      expect(response).to have_http_status(:not_found)
      expect(AI::TextTransformRun.count).to eq(1)
    end

    it "renders the pane as failed when the action is not available" do
      inactive = create(:ai_text_action, label: "Inactive", active: false)

      post ai_text_transform_panes_path, params: start_params.merge(action_id: inactive.id), headers: stream

      expect(response).to have_http_status(:ok)
      expect(AI::TextTransformRun.count).to eq(0)
      expect(response.body).to include('action="append"', "Inactive", "Generation failed")
    end

    it "starts a run of the user's own personal action" do
      own = create(:ai_text_action, label: "Mine", user:)

      post ai_text_transform_panes_path, params: start_params.merge(action_id: own.id), headers: stream

      expect(AI::TextTransformRun.sole).to have_attributes(action: own, user:)
      expect(response.body).to include("Mine")
    end

    it "does not run another user's personal action" do
      foreign = create(:ai_text_action, label: "Someone else's action", user: create(:user))

      post ai_text_transform_panes_path, params: start_params.merge(action_id: foreign.id), headers: stream

      expect(response).to have_http_status(:ok)
      expect(AI::TextTransformRun.count).to eq(0)
      expect(response.body).to include("Generation failed")
      expect(response.body).not_to include("Someone else&#39;s action")
    end

    context "without the permission to edit the work package" do
      current_user { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }

      it "is forbidden" do
        post ai_text_transform_panes_path, params: start_params, headers: stream

        expect(response).to have_http_status(:forbidden)
        expect(AI::TextTransformRun.count).to eq(0)
      end
    end

    context "in a comment of the work package" do
      current_user { create(:user, member_with_permissions: { project => %i[view_work_packages add_work_package_comments] }) }

      let(:comment_params) { start_params.merge(area: "comments") }

      it "starts a run without the permission to edit the work package and keeps the area in the pane" do
        post ai_text_transform_panes_path, params: comment_params, headers: stream

        expect(response).to have_http_status(:ok)
        expect(AI::TextTransformRun.count).to eq(1)
        expect(response.body).to include('name="area" value="comments"')
      end

      it "does not run an action that is not shown in comments" do
        action.update!(usage_scope: "all_work_package_types")

        post ai_text_transform_panes_path, params: comment_params, headers: stream

        expect(AI::TextTransformRun.count).to eq(0)
        expect(response.body).to include("Generation failed")
      ensure
        action.update!(usage_scope: "everywhere")
      end
    end

    it "does not find an invisible work package" do
      post ai_text_transform_panes_path, params: start_params.merge(work_package_id: create(:work_package).id), headers: stream

      expect(response).to have_http_status(:not_found)
    end

    it "does not find a type that is not enabled in the project" do
      other_type = create(:type)

      post ai_text_transform_panes_path,
           params: start_params.except(:work_package_id).merge(project_id: project.id, type_id: other_type.id),
           headers: stream

      expect(response).to have_http_status(:not_found)
      expect(AI::TextTransformRun.count).to eq(0)
    end

    it "rejects invalid parameters" do
      post ai_text_transform_panes_path, params: start_params.merge(request_id: "pane-1"), headers: stream

      expect(response).to have_http_status(:bad_request)
      expect(AI::TextTransformRun.count).to eq(0)
    end

    context "when not logged in" do
      current_user { User.anonymous }

      it "starts no run" do
        post ai_text_transform_panes_path, params: start_params, headers: stream

        expect(response).to have_http_status(:unauthorized)
        expect(AI::TextTransformRun.count).to eq(0)
      end
    end
  end

  describe "instructions" do
    let(:instruction) { "Shorten this to one sentence." }

    def instructed_run(status, *events)
      create(:ai_text_transform_run, :instructed, status, user:, input: "Login page dont work.").tap do |run|
        events.each.with_index(1) { |(kind, payload), seq| create(:ai_text_transform_run_event, run:, seq:, kind:, payload:) }
      end
    end

    describe "POST compose" do
      it "appends a composing pane that carries the input and creates no run" do
        post compose_ai_text_transform_panes_path, params: pane_params.merge(input: "Login page dont work."), headers: stream

        expect(response).to have_http_status(:ok)
        expect(AI::TextTransformRun.count).to eq(0)
        expect(response.body).to include('action="append"', 'targets="body"', 'data-state="composing"',
                                         I18n.t("ai.text_transform.pane.instruction_title"),
                                         'name="instruction"', 'name="input" value="Login page dont work."',
                                         %(name="work_package_id" value="#{work_package.id}"),
                                         I18n.t("ai.text_transform.pane.compose_hint_selection"))
        expect(response.body).not_to include('name="rerun_of"')
      end

      it "shows no hint about the scope when the instruction runs on the whole text" do
        post compose_ai_text_transform_panes_path,
             params: pane_params.merge(scope: "document", input: "Login page dont work."), headers: stream

        expect(response.body).to include('data-state="composing"')
        expect(response.body).not_to include('data-test-selector="ai-text-transform-compose-hint"')
      end

      it "renders a rejected pane when user-defined actions are disallowed",
         with_settings: { ai_text_actions_user_defined: false } do
        post compose_ai_text_transform_panes_path, params: pane_params.merge(input: "Login page dont work."), headers: stream

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Generation failed", "Your own instructions are not available.")
        expect(response.body).not_to include('name="instruction"')
      end

      it "renders a rejected pane without input" do
        post compose_ai_text_transform_panes_path, params: pane_params, headers: stream

        expect(response.body).to include(I18n.t("ai.text_transform.pane.input_blank"))
      end

      context "without the permission to edit the work package" do
        current_user { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }

        it "is forbidden" do
          post compose_ai_text_transform_panes_path, params: pane_params.merge(input: "Text"), headers: stream

          expect(response).to have_http_status(:forbidden)
        end
      end
    end

    describe "POST create with an instruction" do
      it "starts a run of the instruction without an action" do
        expect do
          post ai_text_transform_panes_path,
               params: pane_params.merge(instruction:, input: "Login page dont work."), headers: stream
        end.to have_enqueued_job(AI::TextTransformJob)

        run = AI::TextTransformRun.sole
        expect(run).to have_attributes(action: nil, instruction:, input: "Login page dont work.", status: "queued")
        expect(run.system_prompt).to end_with(instruction)
        expect(response.body).to include('data-state="generating"', I18n.t("ai.text_transform.pane.instruction_title"),
                                         'data-test-selector="ai-text-transform-instruction"', instruction)
      end

      it "runs a new instruction on the input of an earlier run and keeps the request" do
        earlier = instructed_run(:succeeded, ["completed", { "text" => "Login fails." }])

        post ai_text_transform_panes_path,
             params: pane_params.merge(instruction: "Make it friendlier.", rerun_of: earlier.uuid), headers: stream

        rerun = AI::TextTransformRun.where.not(id: earlier.id).sole
        expect(rerun).to have_attributes(instruction: "Make it friendlier.", input: earlier.input, user:)
        expect(response.body).to include(%(data-request-id="#{request_id}"))
      end

      it "cancels the earlier run when it is still running" do
        earlier = instructed_run(:running)

        post ai_text_transform_panes_path,
             params: pane_params.merge(instruction: "Make it friendlier.", rerun_of: earlier.uuid), headers: stream

        expect(earlier.reload.cancel_requested).to be(true)
      end

      it "does not rerun another user's run" do
        other = create(:ai_text_transform_run, :instructed, :succeeded)

        post ai_text_transform_panes_path,
             params: pane_params.merge(instruction: "Make it friendlier.", rerun_of: other.uuid), headers: stream

        expect(response).to have_http_status(:not_found)
      end

      it "does not rerun the run of an action" do
        action_run = run_with_events(:succeeded)

        post ai_text_transform_panes_path,
             params: pane_params.merge(instruction: "Make it friendlier.", rerun_of: action_run.uuid), headers: stream

        expect(response).to have_http_status(:not_found)
      end

      it "repeats a failed run with its instruction" do
        failed = instructed_run(:failed, ["error", { "reason" => "upstream_error", "message" => "Failed." }])

        post ai_text_transform_panes_path, params: pane_params.merge(retry_of: failed.uuid), headers: stream

        expect(AI::TextTransformRun.where.not(id: failed.id).sole)
          .to have_attributes(action: nil, instruction: failed.instruction, input: failed.input)
      end

      it "rejects an instruction together with an action" do
        post ai_text_transform_panes_path,
             params: pane_params.merge(instruction:, action_id: action.id, input: "Text"), headers: stream

        expect(response).to have_http_status(:bad_request)
      end

      it "renders a rejected pane when user-defined actions are disallowed",
         with_settings: { ai_text_actions_user_defined: false } do
        post ai_text_transform_panes_path, params: pane_params.merge(instruction:, input: "Text"), headers: stream

        expect(AI::TextTransformRun.count).to eq(0)
        expect(response.body).to include("Your own instructions are not available.", instruction)
      end
    end

    describe "POST stop" do
      it "cancels the run and turns the pane back into the instruction field without closing it" do
        run = instructed_run(:running)

        post stop_ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

        expect(run.reload.cancel_requested).to be(true)
        expect(response.body).to include('target="ai-text-transforms-result-pane-component-instruction"',
                                         'data-state="composing"', %(name="rerun_of" value="#{run.uuid}"),
                                         instruction)
        expect(response.body).not_to include(AI::TextTransformPanesController::CLOSED_EVENT)
      end

      it "shows the result of a run that finished meanwhile" do
        run = instructed_run(:succeeded, ["completed", { "text" => "Login fails." }])

        post stop_ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

        expect(response.body).to include('data-state="done"', "Login fails.")
      end

      it "does not stop the run of an action" do
        run = run_with_events(:running)

        post stop_ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

        expect(response).to have_http_status(:unprocessable_content)
        expect(run.reload.cancel_requested).to be(false)
      end
    end

    describe "POST save_action" do
      let(:gateway) { AI::TextTransforms::FakeGateway.new(answer: "Shorten to one sentence") }

      before do
        allow(AI::TextTransforms::Gateway).to receive(:build).and_return(gateway)
      end

      it "saves the instruction as a personal action and refreshes the dropdowns" do
        run = instructed_run(:succeeded, ["completed", { "text" => "Login fails." }])

        post save_action_ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

        action = AI::TextAction.personal_for(user).sole
        expect(action).to have_attributes(label: "Shorten to one sentence", prompt: instruction)
        expect(response.body).to include('target="ai-text-transforms-result-pane-component-instruction"',
                                         'data-test-selector="ai-text-transform-saved-action"',
                                         "<strong>Shorten to one sentence</strong>",
                                         edit_my_text_action_path(action),
                                         AI::TextTransformPanesController::ACTIONS_CHANGED_EVENT,
                                         'action="liveRegion"')
        expect(response.body).not_to include('data-test-selector="ai-text-transform-save-instruction"')
      end

      it "saves the instruction only once" do
        run = instructed_run(:succeeded, ["completed", { "text" => "Login fails." }])

        2.times { post save_action_ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream }

        expect(AI::TextAction.personal_for(user).count).to eq(1)
      end

      it "does not save a run that is not done" do
        run = instructed_run(:running)

        post save_action_ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

        expect(response).to have_http_status(:unprocessable_content)
        expect(AI::TextAction.count).to eq(1)
      end

      it "does not save another user's run" do
        other = create(:ai_text_transform_run, :instructed, :succeeded)

        post save_action_ai_text_transform_pane_path(other.uuid), params: pane_params, headers: stream

        expect(response).to have_http_status(:not_found)
      end

      it "is forbidden while user-defined actions are disallowed", with_settings: { ai_text_actions_user_defined: false } do
        run = instructed_run(:succeeded, ["completed", { "text" => "Login fails." }])

        post save_action_ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

        expect(response).to have_http_status(:forbidden)
        expect(AI::TextAction.personal_for(user)).to be_empty
      end
    end

    describe "GET show" do
      it "offers to save the instruction once the run is done" do
        run = instructed_run(:succeeded, ["completed", { "text" => "Login fails." }])

        get ai_text_transform_pane_path(run.uuid, **pane_params, state: "generating"), headers: stream

        expect(response.body).to include('data-test-selector="ai-text-transform-save-instruction"',
                                         save_action_ai_text_transform_pane_path(run.uuid))
      end

      it "updates the instruction once the run is done" do
        run = instructed_run(:succeeded, ["completed", { "text" => "Login fails." }])

        get ai_text_transform_pane_path(run.uuid, **pane_params, state: "generating"), headers: stream

        expect(response.body).to include('target="ai-text-transforms-result-pane-component-instruction"',
                                         'data-test-selector="ai-text-transform-edit-instruction"',
                                         %(name="rerun_of" value="#{run.uuid}"))
      end

      it "leaves the instruction alone while the run streams" do
        run = instructed_run(:running, ["text_delta", { "delta" => "Login" }])

        get ai_text_transform_pane_path(run.uuid, **pane_params, state: "generating"), headers: stream

        expect(response.body).to include('target="ai-text-transforms-result-pane-component-body"')
        expect(response.body).not_to include('target="ai-text-transforms-result-pane-component-instruction"')
      end

      it "does not close the pane for a stopped instruction" do
        run = instructed_run(:cancelled)

        get ai_text_transform_pane_path(run.uuid, **pane_params, state: "generating"), headers: stream

        expect(response).to have_http_status(:no_content)
      end
    end
  end

  context "with the feature flag inactive", with_flag: { ai_text_actions: false } do
    let(:run) { run_with_events(:succeeded, ["completed", { "text" => "Done." }]) }

    it "is not found for create" do
      post ai_text_transform_panes_path, params: start_params, headers: stream

      expect(response).to have_http_status(:not_found)
    end

    {
      show: %i[get ai_text_transform_pane_path],
      destroy: %i[delete ai_text_transform_pane_path],
      apply: %i[post apply_ai_text_transform_pane_path],
      cancel: %i[post cancel_ai_text_transform_pane_path]
    }.each do |name, (verb, path_helper)|
      it "is not found for #{name}" do
        public_send(verb, public_send(path_helper, run.uuid), params: pane_params, headers: stream)

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "GET show" do
    it "answers without content while nothing new happened" do
      run = run_with_events(:running, ["status", { "status" => "running" }])

      get ai_text_transform_pane_path(run.uuid, **pane_params, after: 1), headers: stream

      expect(response).to have_http_status(:no_content)
    end

    it "answers without content once the client has seen the final state" do
      run = run_with_events(:succeeded, ["completed", { "text" => "Done." }])

      get ai_text_transform_pane_path(run.uuid, **pane_params, after: 1, state: "done"), headers: stream

      expect(response).to have_http_status(:no_content)
    end

    it "updates a pane whose run finished after its last event" do
      run = run_with_events(:succeeded, ["completed", { "text" => "Done." }])

      get ai_text_transform_pane_path(run.uuid, **pane_params, after: 1, state: "generating"), headers: stream

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Replace")
    end

    it "updates a pane that carries no context" do
      run = run_with_events(:running, ["text_delta", { "delta" => "Text" }])

      get ai_text_transform_pane_path(run.uuid, **pane_params.except(:work_package_id)), headers: stream

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Text")
    end

    it "streams the text so far as formatted html" do
      run = run_with_events(:running, ["status", { "status" => "running" }], ["text_delta", { "delta" => "**bold** text" }])

      get ai_text_transform_pane_path(run.uuid, **pane_params, after: 1), headers: stream

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('action="update"', 'target="ai-text-transforms-result-pane-component-body"',
                                       'target="ai-text-transforms-result-pane-component-footer"',
                                       "<strong>bold</strong> text", "Generating…",
                                       'data-state="generating"', %(data-run="#{run.uuid}"), 'data-seq="2"')
    end

    it "offers the raw text once completed" do
      run = run_with_events(:succeeded, ["completed", { "text" => "**done**" }])

      get ai_text_transform_pane_path(run.uuid, **pane_params, after: 0), headers: stream

      expect(response.body).to include("<strong>done</strong>", 'value="**done**"', "Replace",
                                       'data-state="done"', apply_ai_text_transform_pane_path(run.uuid))
    end

    it "copies the text the preview shows, with its markup escaped" do
      run = run_with_events(:succeeded, ["completed", { "text" => %(a < b "quoted" </template><img src=x>) }])

      get ai_text_transform_pane_path(run.uuid, **pane_params), headers: stream

      expect(response.body)
        .to include('value="a &lt; b &quot;quoted&quot; &lt;/template&gt;&lt;a href=&quot;x&quot;&gt;Image: x&lt;/a&gt;"')
      expect(response.body).not_to include("<img src=x>")
    end

    context "with mentions the input did not have" do
      let(:group) { create(:group, lastname: "Devs") }
      let(:text) { %(Ask group##{group.id} and <mention data-type="group" data-id="#{group.id}">@Devs</mention>.) }

      it "shows and copies them as plain text and says so once the response is complete" do
        run = run_with_events(:succeeded, ["completed", { "text" => text }])

        get ai_text_transform_pane_path(run.uuid, **pane_params), headers: stream

        body = Nokogiri::HTML5.fragment(response.body)
        expect(body.css("a.user-mention")).to be_empty
        expect(body.text).to include("Ask group #{group.id} and @Devs.")
        expect(body.at_css("clipboard-copy")["value"]).to eq("Ask group #{group.id} and @Devs.")
        expect(response.body).to include("were turned into plain text so no one is notified")
      end

      it "does not say so while generating" do
        run = run_with_events(:running, ["text_delta", { "delta" => text }])

        get ai_text_transform_pane_path(run.uuid, **pane_params, after: 0), headers: stream

        expect(response.body).to include("Ask group #{group.id}")
        expect(response.body).not_to include("were turned into plain text so no one is notified")
      end

      it "keeps the mentions the input had and says nothing" do
        run = run_with_events(:succeeded, ["completed", { "text" => text }])
        run.update_columns(input: "Hi group##{group.id}")

        get ai_text_transform_pane_path(run.uuid, **pane_params), headers: stream

        expect(Nokogiri::HTML5.fragment(response.body).at_css("clipboard-copy")["value"]).to eq(text)
        expect(response.body).not_to include("were turned into plain text so no one is notified")
      end
    end

    it "fails a run that has not moved on for longer than the budget allows and offers to try again" do
      run = run_with_events(:running, ["text_delta", { "delta" => "Partial" }])
      quiet = (AI::TextTransformRun::STALLED_AFTER + 1.minute).ago
      run.update_columns(updated_at: quiet)
      run.events.update_all(created_at: quiet)

      get ai_text_transform_pane_path(run.uuid, **pane_params, after: 1, state: "generating"), headers: stream

      expect(run.reload).to be_failed
      expect(response.body).to include("Generation failed", "Generating the text was interrupted before it finished.",
                                       "Try again", 'data-state="failed"')
    end

    it "shows the text after an unclosed comment" do
      run = run_with_events(:succeeded, ["completed", { "text" => "Intro\n\n<!-- note\n\n## Heading\n\nText after." }])

      get ai_text_transform_pane_path(run.uuid, **pane_params), headers: stream

      expect(response.body).to include("&lt;!-- note", "Heading", "Text after.")
    end

    it "keeps code as code when it shows the text without its markup" do
      text = "<image src=x>\n\n`[[[1:Example]]]`\n\n```\n[[[1:Example]]]\n```\n"
      run = run_with_events(:succeeded, ["completed", { "text" => text }])

      get ai_text_transform_pane_path(run.uuid, **pane_params), headers: stream

      expect(response.body).to include('<code class="op-uc-code">[[[1:Example]]]</code>')
        .and match(%r{<pre class="op-uc-code-block">(?:<code[^>]*>)?\[\[\[1:Example\]\]\]})
      expect(response.body).not_to include("wiki-page-link")
    end

    it "shows the stopped state for a blocked response" do
      run = run_with_events(:failed, ["error", { "reason" => "blocked", "message" => "Blocked." }])

      get ai_text_transform_pane_path(run.uuid, **pane_params), headers: stream

      expect(response.body).to include("Generation stopped", "Try again", 'data-state="stopped"',
                                       %(name="retry_of" value="#{run.uuid}"))
    end

    it "removes the pane of a cancelled run and reports the closed request" do
      run = run_with_events(:cancelled)

      get ai_text_transform_pane_path(run.uuid, **pane_params), headers: stream

      expect(response.body).to include('action="remove"', "op-dispatched:ai-text-transform:closed", request_id)
    end

    it "is forbidden once the permission to edit the work package is gone" do
      run = run_with_events(:succeeded, ["completed", { "text" => "Done." }])
      viewable = create(:project, types: [type])
      create(:member, project: viewable, principal: user, roles: [create(:project_role, permissions: %i[view_work_packages])])
      other = create(:work_package, project: viewable, type:)

      get ai_text_transform_pane_path(run.uuid, **pane_params, work_package_id: other.id), headers: stream

      expect(response).to have_http_status(:forbidden)
    end

    it "does not show another user's run" do
      run = create(:ai_text_transform_run, :running)

      get ai_text_transform_pane_path(run.uuid, **pane_params), headers: stream

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "DELETE destroy" do
    it "cancels a running run, removes the pane and reports the closed request" do
      run = run_with_events(:running)

      delete ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

      expect(run.reload.cancel_requested).to be(true)
      expect(response.body).to include('action="remove"', 'target="ai-text-transforms-result-pane-component"',
                                       "op-dispatched:ai-text-transform:closed", request_id)
    end

    it "leaves a finished run as it is" do
      run = run_with_events(:succeeded, ["completed", { "text" => "Done." }])

      delete ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

      expect(response).to have_http_status(:ok)
      expect(run.reload.cancel_requested).to be(false)
    end

    it "cancels the run even without a valid request id" do
      run = run_with_events(:running)

      delete ai_text_transform_pane_path(run.uuid), params: { request_id: "pane-1" }, headers: stream

      expect(response).to have_http_status(:ok)
      expect(run.reload.cancel_requested).to be(true)
      expect(response.body).to include('action="remove"')
      expect(response.body).not_to include("op-dispatched:ai-text-transform:closed")
    end

    it "closes a pane without a run" do
      delete ai_text_transform_pane_path("rejected"), params: pane_params, headers: stream

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('action="remove"', "op-dispatched:ai-text-transform:closed")
    end

    it "does not cancel another user's run" do
      run = create(:ai_text_transform_run, :running)

      delete ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

      expect(run.reload.cancel_requested).to be(false)
    end
  end

  describe "POST apply" do
    it "hands the completed text of the run to the editor, never the client's" do
      text = %(Fixed < text "quoted" </template>)
      run = run_with_events(:succeeded, ["completed", { "text" => text }])

      post apply_ai_text_transform_pane_path(run.uuid), params: pane_params.merge(text: "Forged."), headers: stream

      expect(response.body).to include('action="dispatchEvent"', "op-dispatched:ai-text-transform:accepted")
      detail = JSON.parse(Nokogiri::HTML5.fragment(response.body).at("turbo-stream")["detail"])
      expect(detail).to eq("requestId" => request_id, "scope" => "selection", "text" => text)
    end

    it "hands over only what the preview shows" do
      text = %(Fixed <macro class="toc"></macro> ![chart](https://example.com/a.png))
      run = run_with_events(:succeeded, ["completed", { "text" => text }])

      post apply_ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

      detail = JSON.parse(Nokogiri::HTML5.fragment(response.body).at("turbo-stream")["detail"])
      expect(detail["text"]).to eq("Fixed  [Image: chart](https://example.com/a.png)")
    end

    it "hands over no image that removing a macro joins together" do
      text = "<macro>\n\n!<macro></macro>[chart](https://example.test/pixel.png)"
      run = run_with_events(:succeeded, ["completed", { "text" => text }])

      post apply_ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

      detail = JSON.parse(Nokogiri::HTML5.fragment(response.body).at("turbo-stream")["detail"])
      expect(detail["text"]).to eq("\n\n[Image: chart](https://example.test/pixel.png)")
    end

    it "hands over no new mention that malformed markup hides" do
      devs = %(<mention class=mention data-type=group data-id=3 data-text=@Devs>@Devs</mention>)
      text = %(<macro>\n\n<div><mention x">#{devs}"></mention></div>)
      run = run_with_events(:succeeded, ["completed", { "text" => text }])

      post apply_ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

      detail = JSON.parse(Nokogiri::HTML5.fragment(response.body).at("turbo-stream")["detail"])
      expect(detail["text"]).to include("@Devs")
      expect(detail["text"]).not_to include("data-type")
    end

    it "hands over new mentions only as plain text" do
      run = run_with_events(:succeeded, ["completed", { "text" => %(Ask group#3 and user:"ann".) }])

      post apply_ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

      detail = JSON.parse(Nokogiri::HTML5.fragment(response.body).at("turbo-stream")["detail"])
      expect(detail["text"]).to eq(%(Ask group 3 and user: "ann".))
    end

    it "hands over code as code when it hands over the text without its markup" do
      text = "<image src=x>\n\n`[[[1:Example]]]`\n\n```\n[[[1:Example]]]\n```\n"
      run = run_with_events(:succeeded, ["completed", { "text" => text }])

      post apply_ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

      detail = JSON.parse(Nokogiri::HTML5.fragment(response.body).at("turbo-stream")["detail"])
      expect(detail["text"]).to eq("`[[[1:Example]]]`\n\n```\n[[[1:Example]]]\n```")
    end

    context "without the permission to edit the work package any more" do
      current_user { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }

      it "is forbidden" do
        run = create(:ai_text_transform_run, :succeeded, user: current_user, action:)

        post apply_ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

        expect(response).to have_http_status(:forbidden)
        expect(response.body).not_to include("op-dispatched")
      end
    end

    it "refuses a run that has not succeeded" do
      run = run_with_events(:running)

      post apply_ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "does not apply another user's run" do
      run = create(:ai_text_transform_run, :succeeded)

      post apply_ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

      expect(response).to have_http_status(:not_found)
    end
  end

  context "with forgery protection", skip_csrf: false do
    it "renders forms that carry an authenticity token" do
      run = run_with_events(:succeeded, ["completed", { "text" => "Done." }])

      get ai_text_transform_pane_path(run.uuid, **pane_params), headers: stream

      expect(response.body.scan('name="authenticity_token"').size).to eq(2)
    end

    it "renders the close, apply, run and save forms of a done instruction with authenticity tokens" do
      run = create(:ai_text_transform_run, :instructed, :succeeded, user:)
      create(:ai_text_transform_run_event, run:, seq: 1, kind: "completed", payload: { "text" => "Done." })

      get ai_text_transform_pane_path(run.uuid, **pane_params, state: "generating"), headers: stream

      expect(response.body.scan('name="authenticity_token"').size).to eq(4)
    end

    it "renders no save form once the instruction is saved" do
      run = create(:ai_text_transform_run, :instructed, :succeeded, user:, saved_action: create(:ai_text_action, user:))
      create(:ai_text_transform_run_event, run:, seq: 1, kind: "completed", payload: { "text" => "Done." })

      get ai_text_transform_pane_path(run.uuid, **pane_params, state: "generating"), headers: stream

      expect(response.body.scan('name="authenticity_token"').size).to eq(3)
    end

    it "refuses to close a pane without a valid token" do
      run = run_with_events(:running)

      delete ai_text_transform_pane_path(run.uuid), params: pane_params, headers: stream

      expect(response).to have_http_status(:unprocessable_content)
      expect(run.reload.cancel_requested).to be(false)
    end
  end

  describe "POST cancel" do
    it "requests cancellation of a running run" do
      run = run_with_events(:running)

      post cancel_ai_text_transform_pane_path(run.uuid)

      expect(response).to have_http_status(:no_content)
      expect(run.reload.cancel_requested).to be(true)
    end

    it "does not touch another user's run" do
      run = create(:ai_text_transform_run, :running)

      post cancel_ai_text_transform_pane_path(run.uuid)

      expect(response).to have_http_status(:not_found)
      expect(run.reload.cancel_requested).to be(false)
    end
  end
end
