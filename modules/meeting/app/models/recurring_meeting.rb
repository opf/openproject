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

class RecurringMeeting < ApplicationRecord
  # Magical maximum of iterations
  MAX_ITERATIONS = 1000
  # Magical maximum of interval, derived from other calendars
  MAX_INTERVAL = 100
  MONTHLY_ORDINALS = [1, 2, 3, 4, -1].freeze
  MONTHLY_WEEKDAYS = %w[sunday monday tuesday wednesday thursday friday saturday].freeze
  MONTHLY_ORDINAL_LABELS = {
    1 => "first",
    2 => "second",
    3 => "third",
    4 => "fourth",
    -1 => "last"
  }.freeze
  include ::Meeting::VirtualStartTime
  include ::Meeting::MeetingUid
  include Redmine::I18n

  belongs_to :project
  belongs_to :author, class_name: "User"

  validates :start_time, :title, :frequency, :end_after, :time_zone, presence: true
  validates :end_date, presence: { if: -> { end_after_specific_date? } }
  validates :iterations,
            numericality: { only_integer: true,
                            greater_than_or_equal_to: 1,
                            less_than_or_equal_to: MAX_ITERATIONS,
                            if: -> { end_after_iterations? } }
  validates :interval,
            numericality: { only_integer: true,
                            greater_than_or_equal_to: 1,
                            less_than_or_equal_to: MAX_INTERVAL,
                            if: -> { !frequency_working_days? } }
  validates :monthly_day,
            presence: true,
            numericality: { only_integer: true,
                            greater_than_or_equal_to: 1,
                            less_than_or_equal_to: 31 },
            if: -> { frequency_monthly_day_of_month? }
  validates :monthly_ordinal,
            inclusion: { in: MONTHLY_ORDINALS },
            if: -> { frequency_monthly_nth_weekday? }
  validates :monthly_weekday,
            inclusion: { in: MONTHLY_WEEKDAYS },
            if: -> { frequency_monthly_nth_weekday? }

  validate :end_date_constraints,
           if: -> { end_after_specific_date? }

  after_initialize :set_defaults

  # Unset any previously set schedule before running validations
  before_validation :unset_schedule

  before_destroy :remove_jobs
  after_save :unset_schedule

  enum :frequency,
       {
         daily: 0,
         working_days: 1,
         weekly: 2,
         monthly_day_of_month: 3,
         monthly_nth_weekday: 4
       },
       prefix: true,
       default: "weekly"

  enum :end_after,
       {
         specific_date: 0,
         iterations: 1,
         never: 3
       },
       prefix: true,
       default: "never"

  has_many :meetings,
           inverse_of: :recurring_meeting,
           dependent: :destroy

  has_one :template, -> { where(template: true) },
          class_name: "Meeting"

  has_many :recurring_meeting_interim_responses,
           inverse_of: :recurring_meeting,
           dependent: :destroy

  has_many :historic_schedules,
           -> { order(id: :asc) },
           class_name: "RecurringMeetings::HistoricSchedule",
           inverse_of: :recurring_meeting,
           dependent: :destroy

  scope :visible, ->(*args) {
    includes(:project)
      .references(:projects)
      .merge(Project.allowed_to(args.first || User.current, :view_meetings))
  }

  scope :participated_by, ->(user) {
    left_outer_joins(template: :participants).where(participants: { user_id: user.id })
  }

  # Virtual attributes that can be passed on to the template on save
  virtual_attribute :location do
    nil
  end
  virtual_attribute :duration do
    nil
  end
  virtual_attribute :notify do
    nil
  end

  def will_end?
    last_occurrence.present?
  end

  def has_ended?
    will_end? && last_occurrence < Time.zone.now
  end

  def notify?
    template&.notify?
  end

  def human_frequency
    case frequency
    when "working_days"
      I18n.t("recurring_meeting.frequency.working_days")
    when "monthly_day_of_month", "monthly_nth_weekday"
      I18n.t("recurring_meeting.frequency.x_monthly", count: interval)
    else
      I18n.t("recurring_meeting.frequency.x_#{frequency}", count: interval)
    end
  end

  def monthly_ordinal_label
    key = MONTHLY_ORDINAL_LABELS[monthly_ordinal]
    return I18n.t(:label_empty_element) unless key

    I18n.t("recurring_meeting.monthly.inflected_ordinal.#{key}")
  end

  def monthly_weekday_label
    index = Date::DAYNAMES.index(monthly_weekday.to_s.capitalize)
    return I18n.t(:label_empty_element) if index.nil?

    I18n.t("date.day_names")[index]
  end

  def human_day_of_week
    I18n.t("recurring_meeting.frequency.every_weekday", day_of_the_week: weekday)
  end

  def weekday
    return I18n.t(:label_empty_element) if start_time.blank?

    I18n.l(start_time, format: "%A")
  end

  def date
    ordinalize(start_time.day)
  end

  def start_time
    super&.in_time_zone(time_zone)
  end

  def current_schedule_end
    current_schedule_start + template.duration.hours
  end

  def time_zone_differs?
    time_zone != User.current.time_zone
  end

  def time_zone
    time_zone_string = super
    zone = ActiveSupport::TimeZone[time_zone_string] if time_zone_string.present?

    zone || User.current.time_zone
  end

  def schedule
    @schedule ||= build_schedule(start_time)
  end

  def ical_schedule
    @ical_schedule ||= build_schedule(current_schedule_start, only_upcoming_iterations: true)
  end

  # The recurrence rule without the end rule applied.
  # This is used to define the UNTIL rule for previous schedules.
  def frequency_rule # rubocop:disable Metrics/AbcSize
    return unless positive_interval?

    case frequency
    when "daily"
      IceCube::Rule.daily(interval)
    when "working_days"
      IceCube::Rule
        .weekly(interval)
        .day(*Setting.working_day_names)
    when "weekly"
      IceCube::Rule.weekly(interval)
    when "monthly_day_of_month"
      return if monthly_day.nil?

      IceCube::Rule.monthly(interval).day_of_month(monthly_day)
    when "monthly_nth_weekday"
      return if monthly_weekday.blank? || monthly_ordinal.nil?

      IceCube::Rule.monthly(interval).day_of_week(monthly_weekday_rule)
    else
      raise ArgumentError, "Invalid frequency: #{frequency}"
    end
  end

  def base_schedule # rubocop:disable Metrics/AbcSize,Metrics/PerceivedComplexity
    return unless frequency_working_days? || positive_interval?

    case frequency
    when "daily"
      if interval == 1
        human_frequency
      else
        I18n.t("recurring_meeting.in_words.daily_interval", interval:)
      end
    when "working_days"
      I18n.t("recurring_meeting.in_words.working_days")
    when "weekly"
      if interval == 1
        I18n.t("recurring_meeting.in_words.weekly", weekday:)
      else
        I18n.t("recurring_meeting.in_words.weekly_interval", interval:, weekday:)
      end
    when "monthly_day_of_month"
      if interval == 1
        I18n.t("recurring_meeting.in_words.monthly_day", day: ordinalize(monthly_day))
      else
        I18n.t("recurring_meeting.in_words.monthly_day_interval", interval:, day: ordinalize(monthly_day))
      end
    when "monthly_nth_weekday"
      if interval == 1
        I18n.t("recurring_meeting.in_words.monthly_nth_weekday",
               ordinal: monthly_ordinal_label,
               weekday: monthly_weekday_label)
      else
        I18n.t("recurring_meeting.in_words.monthly_nth_weekday_interval",
               interval:,
               ordinal: monthly_ordinal_label,
               weekday: monthly_weekday_label)
      end
    end
  end

  def full_schedule_in_words
    base = base_schedule
    return if base.blank?

    time = "#{format_time(start_time, time_zone:, include_date: false)} (#{friendly_timezone_name(time_zone)})"
    if has_ended?
      I18n.t("recurring_meeting.in_words.full_past",
             base:,
             time:,
             end_date: format_date(last_occurrence))
    elsif will_end?
      I18n.t("recurring_meeting.in_words.full",
             base:,
             time:,
             end_date: format_date(last_occurrence))
    else
      I18n.t("recurring_meeting.in_words.never_ending",
             base:,
             time:)
    end
  end

  def human_frequency_schedule
    base = base_schedule
    return if base.blank?

    formatted_time = format_time(start_time, time_zone:, include_date: false)
    time = time_zone_differs? ? "#{formatted_time} (#{friendly_timezone_name(time_zone)})" : formatted_time
    I18n.t("recurring_meeting.in_words.frequency",
           base:,
           time:)
  end

  # Attributes that affect the recurrence schedule itself (not template-only fields like location).
  SCHEDULE_ATTRIBUTES = %w[frequency monthly_day monthly_ordinal monthly_weekday start_date start_time
                           start_time_hour time_zone iterations interval end_after end_date].freeze

  def reschedule_required?(previous: false)
    (previous ? previous_changes : changes)
      .keys
      .intersect?(SCHEDULE_ATTRIBUTES + %w[location])
  end

  def schedule_changed?(previous: false)
    (previous ? previous_changes : changes)
      .keys
      .intersect?(SCHEDULE_ATTRIBUTES)
  end

  # Bump the SEQUENCE value of the ICS series event.
  # Previously, this value would simply match the template's lock_version, but that increases far more often.
  # By using an explicit database-backed value, we can control when we want to bump it.
  def bump_ical_sequence!
    increment!(:ical_sequence)
  end

  def last_historic_schedule
    historic_schedules.last
  end

  def scheduled_occurrences(limit:, from_time: Time.current)
    schedule&.next_occurrences(limit, from_time) || []
  end

  def first_occurrence
    @first_occurrence ||= schedule&.first
  end

  def last_occurrence
    return if end_after_never?

    @last_occurrence ||= schedule&.last
  end

  def next_occurrence(from_time: Time.current)
    schedule&.next_occurrence(from_time)&.to_time
  end

  def first_available_occurrence(from_time: Time.current)
    skipped_cancelled = []
    skipped_closed = []
    time = from_time

    while (occurrence = next_occurrence(from_time: time))
      if meetings.not_templated.cancelled.exists?(recurrence_start_time: occurrence)
        skipped_cancelled << occurrence
        time = occurrence
      elsif meetings.not_templated.find_by(recurrence_start_time: occurrence)&.closed?
        skipped_closed << occurrence
        time = occurrence
      else
        return { occurrence:, skipped_cancelled:, skipped_closed: }
      end
    end

    nil
  end

  def previous_occurrence(from_time: Time.current)
    schedule&.previous_occurrence(from_time)&.to_time
  end

  def occurs_at?(time)
    schedule&.occurs_at?(time) || false
  end

  def remaining_occurrences(after_time: Time.current)
    return if schedule.nil?

    case end_after
    when "specific_date"
      schedule.occurrences_between(after_time, end_date.to_time(:utc).end_of_day)
    when "iterations"
      schedule.remaining_occurrences(after_time)
    end
  end

  def scheduled_instances(upcoming: true)
    direction = upcoming ? :asc : :desc

    scope = meetings
      .not_templated
      .where.not(recurrence_start_time: nil)
      .order(recurrence_start_time: direction)

    if upcoming
      scope.where(recurrence_start_time: Time.current..)
    else
      scope.not_cancelled.where(recurrence_start_time: ...Time.current)
    end
  end

  def upcoming_instantiated_meetings
    @upcoming_instantiated_meetings ||= meetings
      .not_templated
      .not_cancelled
      .where.not(recurrence_start_time: nil)
      .where("meetings.start_time + (interval '1 hour' * meetings.duration) >= ?", Time.current)
      .order(recurrence_start_time: :asc)
  end

  def ongoing_meetings
    upcoming_instantiated_meetings
      .where(start_time: ..Time.current)
  end

  def upcoming_cancelled_meetings
    # Include ongoing cancelled meetings by going back one duration-length in time
    meetings
      .not_templated
      .cancelled
      .where.not(recurrence_start_time: nil)
      .where(recurrence_start_time: (Time.current - template.duration.hours)..)
      .order(recurrence_start_time: :asc)
  end

  def instantiated_meetings
    meetings
      .not_templated
      .not_cancelled
  end

  def actual_start_differs?
    return false if start_time.blank?
    return false if first_occurrence.blank?

    first_occurrence != start_time
  end

  def occurrence_count_until_end_date
    return unless end_after_specific_date?
    return if end_date.blank? || start_time.blank?
    return if parsed_start_date.present? && end_date < parsed_start_date
    return unless schedule

    schedule.next_occurrences(MAX_ITERATIONS + 1, Time.current).size
  end

  def end_date_for_iterations
    return unless end_after_iterations?
    return if iterations.blank? || start_time.blank?
    return unless iterations.between?(1, MAX_ITERATIONS)

    last_occurrence
  end

  private

  def unset_schedule
    @schedule = nil
    @first_occurrence = nil
    @last_occurrence = nil
  end

  def build_schedule(schedule_start, only_upcoming_iterations: false)
    rule = frequency_rule
    return if rule.nil?

    IceCube::Schedule.new(schedule_start, duration: template&.duration).tap do |s|
      s.add_recurrence_rule count_rule(rule, only_upcoming_iterations:)
      exclude_non_working_days(s) if frequency_working_days?
    end
  end

  def positive_interval?
    interval.is_a?(Integer) && interval.positive?
  end

  def end_date_constraints
    return if end_date.nil?

    if parsed_start_date.present? && end_date < parsed_start_date
      errors.add(:end_date, :after, date: format_date(parsed_start_date))
    end
  end

  def exclude_non_working_days(schedule)
    NonWorkingDay
      .where(date: start_date...)
      .pluck(:date)
      .each do |date|
        schedule.add_exception_time(date.to_time(:utc))
    end
  end

  def monthly_weekday_rule
    { monthly_weekday.to_sym => [monthly_ordinal] }
  end

  def count_rule(rule, only_upcoming_iterations: false)
    case end_after
    when "specific_date"
      rule.until((end_date + 1.day).to_time(:utc))
    when "iterations"
      rule.count(iterations_for_schedule(only_upcoming_iterations: only_upcoming_iterations))
    else
      rule
    end
  end

  def iterations_for_schedule(only_upcoming_iterations:)
    if only_upcoming_iterations
      remaining_occurrences(after_time: current_schedule_start).size
    else
      iterations
    end
  end

  def set_defaults # rubocop:disable Metrics/AbcSize,Metrics/PerceivedComplexity
    self.end_date ||= 1.year.from_now if end_after_specific_date?
    self.monthly_day ||= start_time&.day || 1 if frequency_monthly_day_of_month?

    if frequency_monthly_nth_weekday?
      self.monthly_ordinal ||= 1
      self.monthly_weekday ||= Date::DAYNAMES[start_time&.wday || 1].downcase
    end
  end

  def remove_jobs
    RecurringMeetings::InitNextOccurrenceJob.delete_jobs(self)
  end
end
