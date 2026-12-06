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

RSpec.describe AI::TextTransforms::Execution,
               with_flag: { ai_text_actions: true } do
  let(:run) { create(:ai_text_transform_run) }
  let(:time) { { now: 0.0 } }
  let(:clock) { -> { time[:now] } }
  let(:advance) { ->(seconds) { time[:now] += seconds } }

  def execute(gateway)
    described_class.new(run, gateway:, clock:).call
    run.reload
  end

  def events
    run.events.order(:seq).map { |event| [event.seq, event.kind, event.payload] }
  end

  it "streams deltas in flush windows and completes with the full text" do
    gateway = AI::TextTransforms::FakeGateway.new(deltas: %w[a b c], before_each: -> { advance.call(0.3) })

    execute(gateway)

    expect(run).to be_succeeded
    expect(run.finished_at).to be_present
    expect(events).to eq([
                           [1, "status", { "status" => "running" }],
                           [2, "text_delta", { "delta" => "ab" }],
                           [3, "text_delta", { "delta" => "c" }],
                           [4, "completed", { "text" => "abc" }]
                         ])
  end

  it "builds the completed text from the deltas, not from the gateway's return value" do
    gateway = AI::TextTransforms::FakeGateway.new(deltas: %w[a b])
    allow(gateway).to receive(:stream).and_wrap_original do |original, **args, &block|
      original.call(**args, &block)
      nil
    end

    execute(gateway)

    expect(run).to be_succeeded
    expect(events.last).to eq([3, "completed", { "text" => "ab" }])
  end

  it "sends the stored prompt, the input and the budget to the gateway" do
    gateway = AI::TextTransforms::FakeGateway.new(deltas: %w[a])

    execute(gateway)

    expect(gateway.calls).to eq([{ system: run.system_prompt, user: run.input, timeout: described_class::BUDGET }])
  end

  it "ends cancelled with only the status event when cancellation is requested between flushes" do
    gateway = AI::TextTransforms::FakeGateway.new(deltas: %w[a b c d],
                                                  before_each: lambda {
                                                    advance.call(0.6)
                                                    run.update_column(:cancel_requested, true)
                                                  })

    execute(gateway)

    expect(run).to be_cancelled
    expect(run.finished_at).to be_present
    expect(events).to eq([[1, "status", { "status" => "running" }]])
  end

  it "ends cancelled on the first empty delta after cancellation is requested" do
    received = 0
    gateway = AI::TextTransforms::FakeGateway.new(deltas: ["", "", "", "a"],
                                                  before_each: lambda {
                                                    received += 1
                                                    advance.call(0.6)
                                                    run.update_column(:cancel_requested, true)
                                                  })

    execute(gateway)

    expect(received).to eq(1)
    expect(run).to be_cancelled
    expect(events).to eq([[1, "status", { "status" => "running" }]])
  end

  it "fails with timeout on the first empty delta past the budget" do
    received = 0
    gateway = AI::TextTransforms::FakeGateway.new(deltas: ["", "", "a"],
                                                  before_each: lambda {
                                                    received += 1
                                                    advance.call(200)
                                                  })

    execute(gateway)

    expect(received).to eq(1)
    expect(run).to be_failed
    expect(events.last[1..]).to eq(["error", { "message" => "The AI service did not respond in time.", "reason" => "timeout" }])
  end

  it "ends cancelled when cancellation is requested within the first flush window" do
    gateway = AI::TextTransforms::FakeGateway.new(deltas: %w[a],
                                                  before_each: -> { run.update_column(:cancel_requested, true) })

    execute(gateway)

    expect(run).to be_cancelled
    expect(events).to eq([[1, "status", { "status" => "running" }]])
  end

  it "stops without touching a run that was failed as interrupted mid-stream" do
    gateway = AI::TextTransforms::FakeGateway.new(deltas: %w[a b c],
                                                  before_each: lambda {
                                                    advance.call(0.6)
                                                    AI::TextTransformRun.find(run.id).fail!(:interrupted)
                                                  })

    execute(gateway)

    expect(run).to be_failed
    expect(events.pluck(1)).to eq(%w[status error])
    expect(events.last[2]).to include("reason" => "interrupted")
  end

  it "does not complete a run that was failed as interrupted after the final liveness check" do
    gateway = AI::TextTransforms::FakeGateway.new(deltas: %w[a])
    interrupted = false
    allow(AI::TextTransformRun).to receive(:find_by).and_wrap_original do |original, *args|
      original.call(*args).tap do
        AI::TextTransformRun.find(run.id).fail!(:interrupted) unless interrupted
        interrupted = true
      end
    end

    execute(gateway)

    expect(run).to be_failed
    expect(events.pluck(1)).to include("error").and exclude("completed")
  end

  it "records no text after the run was failed between the liveness check and the flush" do
    gateway = AI::TextTransforms::FakeGateway.new(deltas: %w[a])
    allow(AI::TextTransformRun).to receive(:find_by).and_wrap_original do |original, *args|
      original.call(*args).tap { AI::TextTransformRun.find(run.id).fail!(:interrupted) }
    end

    execute(gateway)

    expect(events.pluck(1)).to eq(%w[status error])
  end

  it "records no running status after a run that another writer failed right after it started" do
    gateway = AI::TextTransforms::FakeGateway.new(deltas: %w[a])
    allow(run).to receive(:start!).and_wrap_original do |original|
      original.call.tap { AI::TextTransformRun.find(run.id).fail!(:interrupted) }
    end

    execute(gateway)

    expect(run).to be_failed
    expect(events.pluck(1)).to eq(%w[status error])
  end

  it "does not start a run that is no longer queued" do
    gateway = AI::TextTransforms::FakeGateway.new(deltas: %w[a])
    AI::TextTransformRun.where(id: run.id).update_all(status: "failed")

    execute(gateway)

    expect(run).to be_failed
    expect(gateway.calls).to be_empty
    expect(events).to be_empty
  end

  it "stops silently when the run was deleted mid-stream" do
    gateway = AI::TextTransforms::FakeGateway.new(deltas: %w[a b],
                                                  before_each: lambda {
                                                    advance.call(0.6)
                                                    AI::TextTransformRun.where(id: run.id).delete_all
                                                  })

    expect { described_class.new(run, gateway:, clock:).call }.not_to raise_error
    expect(AI::TextTransformRun.exists?(run.id)).to be(false)
  end

  it "stops silently when the user and with them the run were deleted before the upstream error" do
    gateway = AI::TextTransforms::FakeGateway.new(deltas: %w[a b],
                                                  error: AI::TextTransforms::Errors::Upstream.new("detail"),
                                                  raise_after: 1,
                                                  before_each: lambda {
                                                    NotificationSetting.where(user_id: run.user_id).delete_all
                                                    User.where(id: run.user_id).delete_all
                                                  })

    expect { described_class.new(AI::TextTransformRun.find(run.id), gateway:, clock:).call }.not_to raise_error
  end

  it "fails with timeout when the budget is exceeded" do
    gateway = AI::TextTransforms::FakeGateway.new(deltas: %w[a b], before_each: -> { advance.call(200) })

    execute(gateway)

    expect(run).to be_failed
    expect(events.last[1..]).to eq(["error", { "message" => "The AI service did not respond in time.", "reason" => "timeout" }])
    expect(run.error_message).to eq("The AI service did not respond in time.")
  end

  {
    AI::TextTransforms::Errors::NotAvailable => ["not_available", "The text assistant is not available."],
    AI::TextTransforms::Errors::ConnectionFailed => ["connection_failed", "The AI service could not be reached."],
    AI::TextTransforms::Errors::TimedOut => ["timeout", "The AI service did not respond in time."],
    AI::TextTransforms::Errors::RateLimited => ["rate_limited", "The AI service is busy. Try again in a moment."],
    AI::TextTransforms::Errors::ContextTooLong => ["context_too_long",
                                                   "The text is too long for the AI model. Shorten it and try again."],
    AI::TextTransforms::Errors::Upstream => ["upstream_error", "The AI service returned an error."]
  }.each do |error_class, (reason, message)|
    it "maps #{error_class.name.demodulize} to #{reason} without the upstream text" do
      execute(AI::TextTransforms::FakeGateway.new(error: error_class.new("upstream detail")))

      expect(run).to be_failed
      expect(events.last[1..]).to eq(["error", { "message" => message, "reason" => reason }])
      expect(run.error_message).to eq(message)
    end
  end

  it "translates the error message into the language of the run's user" do
    run.user.update!(language: "de")

    execute(AI::TextTransforms::FakeGateway.new(error: AI::TextTransforms::Errors::Upstream.new("detail")))

    expect(run.error_message).to eq(I18n.t("ai.text_transform.errors.upstream_error", locale: :de))
    expect(run.error_message).not_to eq(I18n.t("ai.text_transform.errors.upstream_error", locale: :en))
    expect(I18n.locale).to eq(:en)
  end

  it "marks the run failed with upstream_error and re-raises unexpected errors" do
    gateway = AI::TextTransforms::FakeGateway.new(error: RuntimeError.new("boom"))

    expect { described_class.new(run, gateway:, clock:).call }.to raise_error(RuntimeError, "boom")
    expect(run.reload).to be_failed
    expect(events.last[1..]).to eq(["error", { "message" => "The AI service returned an error.", "reason" => "upstream_error" }])
  end

  it "fails with not_available before streaming when the action is inactive" do
    run.action.update!(active: false)
    gateway = AI::TextTransforms::FakeGateway.new(deltas: %w[a])

    execute(gateway)

    expect(run).to be_failed
    expect(gateway.calls).to be_empty
    expect(events).to eq([[1, "error", { "message" => "The text assistant is not available.", "reason" => "not_available" }]])
  end

  context "with a run of an instruction" do
    let(:run) { create(:ai_text_transform_run, :instructed) }

    it "streams the instruction's result" do
      execute(AI::TextTransforms::FakeGateway.new(deltas: %w[a]))

      expect(run).to be_succeeded
    end

    it "fails with not_available when user-defined actions were disallowed meanwhile",
       with_settings: { ai_text_actions_user_defined: false } do
      gateway = AI::TextTransforms::FakeGateway.new(deltas: %w[a])

      execute(gateway)

      expect(run).to be_failed
      expect(gateway.calls).to be_empty
    end
  end

  context "with a run of another user's personal action" do
    let(:run) { create(:ai_text_transform_run, action: create(:ai_text_action, :personal)) }

    it "fails with not_available" do
      execute(AI::TextTransforms::FakeGateway.new(deltas: %w[a]))

      expect(run).to be_failed
    end
  end
end
