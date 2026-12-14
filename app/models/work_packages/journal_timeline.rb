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

# Reads historic work package attributes at many points in time at once.
#
# Every condition on a journalized column belongs in the constructor rather than chained onto
# the result: filters there run alongside the visibility check, as soon as possible,
# whereas anything chained afterwards runs after both. They belong on the journalized
# columns rather than on the current work_packages row, because membership is historic -- a work
# package moved out of a project drops out of the series from that point onwards.
class WorkPackages::JournalTimeline
  def initialize(journals = Journal::WorkPackageJournal.all, ticks:, user: User.current)
    @journals = journals
    @ticks = Array(ticks)
    @user = user
  end

  attr_reader :journals, :ticks, :user

  # Returns a relation of Entry, representing one row per (tick, work package) with a +tick+ column
  # and the journalized attribute values in effect at that tick:
  #
  #     WorkPackages::JournalTimeline.new(
  #       Journal::WorkPackageJournal.where(project_id: project.id,
  #                                         sprint_id: sprint.id,
  #                                         status_id: open_statuses),
  #       ticks:
  #     ).relation
  #       .group(:tick)
  #       .sum(:story_points)
  #
  # Entries are read-only and carry no work package behavior; see Entry.
  def relation
    return Entry.unscoped.none if ticks.empty?

    from(ticked_journals)
  end

  # Returns one value per tick and named measurement, aggregated over the journals matching
  # the filters and visibility constraint in effect at that tick.
  #
  # Visibility and filter constraints affect which journals are considered. On this set,
  # measurements can be taken.
  #
  # Depending on the measurements provided, either counts or sums on the journals matching it.
  # * hash: count - an empty one counts all. One specifying a filter counts only those matching it.
  # * column symbol: sums the values. This cannot be narrowed down as a hash can.
  #
  # E.g.:
  #     WorkPackages::JournalTimeline.new(
  #       Journal::WorkPackageJournal.where(project_id: project.id,
  #                                         sprint_id: sprint.id,
  #                                         status_id: open_statuses),
  #       ticks:
  #     ).series(
  #       count: {},                             # count all work packages that existed per tick.
  #       blocked: { type_id: blocker_types },   # count all work packages of a blocked type per tick.
  #       points: :story_points                  # sum the story points per tick.
  #     )
  #     # => { count:   { Time(UTC) => 12.0, ... },
  #     #      blocked: { Time(UTC) => 2.0, ... },
  #     #      points:  { Time(UTC) => 34.0, ... } }
  #
  # For per-tick aggregates, use this rather than grouping #relation.
  #
  # A journal is reduced to the information on what ticks it is in effect at, adding its value (sum or count) where it
  # starts and taking it away after it ends.
  # A journal added and removed between two ticks is in effect neutral and therefore ignored.
  def series(**measures)
    return measures.transform_values { {} } if ticks.empty?

    at, *values = connection.select_rows(series_sql(measures)).transpose

    measures.keys.zip(values.map { at.zip(it).to_h }).to_h
  end

  private

  def journal_class = Journal::WorkPackageJournal

  def from(scope) = Entry.unscoped.from(Arel.sql("(#{scope.to_sql}) #{Entry.table_name}"))

  # Spreading last keeps the row-multiplying step off the visibility check.
  def ticked_journals
    from(visible_journals)
      .joins(ticks_join)
      .select("ticks.tick", "#{Entry.table_name}.*")
  end

  # The sql runs through multiple queries:
  # * tick_list: a list of all ticks, used to generate the series.
  # * changes_at_tick_index: per journal in effect at one tick or more, the index of the tick
  #   its values are added at and the one they are removed at.
  #   Contains every measurement's value as well.
  # * deltas: the amount the values change at each tick.
  # * final select: the running sum of the deltas per tick, i.e. the values in effect at each tick.
  #
  # tick_list is read twice, which would materialize it, and reading a materialized CTE keeps
  # the planner from reading the journals in parallel.
  def series_sql(measures)
    names = Array.new(measures.size) { "measure_#{it}" }
    running_sums = names.zip(measures.keys).map do |name, key|
      "CAST(coalesce(sum(deltas.#{name}) OVER (ORDER BY ticks.index), 0) AS float8) AS #{connection.quote_column_name(key)}"
    end

    <<~SQL.squish
      WITH tick_list AS NOT MATERIALIZED (SELECT #{tick_array} AS ticks),
           changes_at_tick_index AS (#{changes_at_tick_index_sql(measures.values, names)}),
           deltas AS (#{deltas_sql(names)})

      SELECT ticks.tick, #{running_sums.join(', ')}
        FROM tick_list, unnest(tick_list.ticks) WITH ORDINALITY AS ticks(tick, index)
        LEFT JOIN deltas ON deltas.tick_index = ticks.index
       ORDER BY ticks.index
    SQL
  end

  def deltas_sql(names)
    <<~SQL.squish
      SELECT tick_index, #{names.map { "sum(#{it}) AS #{it}" }.join(', ')}
        FROM (SELECT added_at_tick_index AS tick_index, #{names.join(', ')} FROM changes_at_tick_index
              UNION ALL
              SELECT removed_at_tick_index AS tick_index, #{names.map { "-#{it}" }.join(', ')} FROM changes_at_tick_index) changes
       GROUP BY tick_index
    SQL
  end

  # A journal's value is added at +added_at_tick_index+ and removed again at
  # +removed_at_tick_index+. A journal still in effect at the last tick, either because it is never
  # replaced (no upper bound) or because its upper bound lies past the last tick, receives a
  # removal index larger than the number of ticks, so no tick joins it later.
  # Journals whose added_at index is not smaller than their removed_at index are dropped here: they
  # were replaced before the next tick and so are in effect at none.
  def changes_at_tick_index_sql(measures, names)
    <<~SQL.squish
      SELECT * FROM (
        SELECT #{tick_index_from('lower(validity_period)')} AS added_at_tick_index,
               #{tick_index_from("coalesce(upper(validity_period), 'infinity')")} AS removed_at_tick_index,
               #{measures.zip(names).map { |measure, name| "#{measure_sql(measure)} AS #{name}" }.join(', ')}
          FROM (#{visible_journals.to_sql}) #{Entry.table_name}, tick_list
      ) changes_at_tick_index
      WHERE added_at_tick_index < removed_at_tick_index
    SQL
  end

  # The index of the first tick at or after an instant, snapping a journal's bounds onto the ticks.
  # width_bucket counts the ticks at or before the instant; stepping back a microsecond, the
  # smallest unit a timestamp has, counts only those before it, so that an instant falling exactly
  # on a tick maps to that tick.
  def tick_index_from(instant)
    "width_bucket(#{instant} - interval '1 microsecond', tick_list.ticks) + 1"
  end

  def measure_sql(measure)
    case measure
    when Symbol then "CAST(coalesce(#{Entry.table_name}.#{connection.quote_column_name(measure)}, 0) AS numeric)"
    when {} then "1"
    when Hash then "CASE WHEN #{condition_sql(measure)} THEN 1 ELSE 0 END"
    else raise ArgumentError, "A measure is a column name (Symbol) or a condition (Hash), got #{measure.inspect}"
    end
  end

  def condition_sql(condition)
    connection.unprepared_statement do
      connection.to_sql(Entry.unscoped.where(condition).where_clause.ast)
    end
  end

  def connection = journal_class.connection

  # Visibility is decided per journal rather than per work package; see
  # Journal::WorkPackageJournal.allowed_to. WorkPackage.visible would include all journals of a
  # work package that was ever in a project the user has a membership in.
  def visible_journals
    journals
      .allowed_to(user, :view_work_packages)
      .joins(:journal)
      .where(interval_condition)
      .select(journal_selects)
  end

  def journal_selects
    [
      "#{journal_class.table_name}.*",
      "#{Journal.table_name}.journable_id AS work_package_id",
      "#{Journal.table_name}.id AS journal_id",
      "#{Journal.table_name}.validity_period",
      "#{Journal.table_name}.updated_at"
    ]
  end

  def interval_condition
    sanitize("#{Journal.table_name}.validity_period && tstzrange(:from, :to, '[]')",
             from: ticks.min,
             to: ticks.max)
  end

  # One array literal with a single cast rather than a VALUES row per tick, which halves the
  # statement for the tick counts an hourly series produces.
  def ticks_join
    <<~SQL.squish
      INNER JOIN unnest(#{tick_array}) AS ticks(tick)
        ON #{Entry.table_name}.validity_period @> ticks.tick
    SQL
  end

  def tick_array
    sanitize("CAST(ARRAY[:ticks] AS timestamptz[])", ticks:)
  end

  def sanitize(statement, **binds) = journal_class.sanitize_sql_array([statement, binds])
end
