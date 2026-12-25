# frozen_string_literal: true

module Planner
  class TextTodoMessageComponent < ApplicationComponent
    include OpPrimer::ComponentHelpers

    def initialize(user:, time:)
      super()
      @user = user
      @time = time
    end

    private

    attr_reader :user, :time
  end
end
