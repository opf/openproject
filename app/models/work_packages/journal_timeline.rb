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
# Returns a relation of Entry, carrying one row per (tick, work package) with a +tick+ column
# and the journalized attribute values in effect at that tick:
#
#     WorkPackages::JournalTimeline.new(
#       Journal::WorkPackageJournal.where(project_id: project.id,
#                                         sprint_id: sprint.id,
#                                         status_id: open_statuses),
#       ticks:
#     ).relation
#       .group(:tick)
#       .sum(:story_points)                    # => { Time(UTC) => Float }
#
# Entries are read-only and carry no work package behavior; see Entry.
#
# A single tick is the frozen-snapshot case and needs no separate code path.
#
# Every condition on a journalized column belongs in the constructor rather than chained onto
# the result: filters there run alongside the visibility check and before the row-multiplying
# tick spread, whereas anything chained afterwards runs after both. They belong on the journalized
# columns rather than on the current work_packages row, because membership is historic -- a work
# package moved out of a sprint drops out of the series from that point onwards.
class WorkPackages::JournalTimeline
  def initialize(journals = Journal::WorkPackageJournal.all, ticks:, user: User.current)
    @journals = journals
    @ticks = Array(ticks)
    @user = user
  end

  attr_reader :journals, :ticks, :user

  def relation
    return Entry.unscoped.none if ticks.empty?

    from(ticked(visible_journals))
  end

  # Like +relation+, but carrying only +work_package_id+ and the given +columns+, for
  # aggregating over them:
  #
  #     timeline.collapsed.group(:tick).count
  #     timeline.collapsed(:story_points).group(:tick).sum(:story_points)
  #
  # A work package's journals are merged wherever none of +columns+ changed before the ticks
  # are spread, which is what keeps a sprint with thousands of journals among a few dozen work
  # packages cheap.
  def collapsed(*columns)
    return Entry.unscoped.none if ticks.empty?

    from(ticked(merged_journals(columns)))
  end

  # How the number of work packages matching each of the named +conditions+ moved over the
  # interval the ticks span, without sampling any tick: one row per instant at which any of them
  # changed, carrying +at+ and, per name, by how much. An empty condition stands for every
  # work package the journals hold.
  #
  #     timeline.transitions(created: {}, resolved: { status_id: closed_ids })
  #       .pluck(:at, :created, :resolved)  # => [[Time, 1, 0], [Time, 0, 1], ...]
  #
  # Consecutive journals of a work package matching the same condition are merged first, so an
  # edit that leaves it matching is no change. What is left out is how many matched when the
  # interval opened, which is why these say how far a count moved rather than what it stood at.
  def transitions(**conditions)
    return Entry.unscoped.none if ticks.empty? || conditions.empty?

    Entry.unscoped.from(Arel.sql("(#{transitions_sql(conditions)}) #{Entry.table_name}"))
  end

  private

  def journal_class = Journal::WorkPackageJournal

  def from(scope) = Entry.unscoped.from(Arel.sql("(#{scope.to_sql}) #{Entry.table_name}"))

  def transitions_sql(conditions)
    names = conditions.keys.map { connection.quote_column_name(it) }

    <<~SQL.squish
      WITH periods AS (#{periods_sql(conditions.values, names)}),
           changes AS (#{changes_sql(names)})
      SELECT at, #{names.map { "sum(#{it}) AS #{it}" }.join(', ')}
        FROM changes
       WHERE #{changes_interval_condition}
       GROUP BY at
      HAVING #{names.map { "sum(#{it}) <> 0" }.join(' OR ')}
    SQL
  end

  def periods_sql(conditions, names)
    <<~SQL.squish
      SELECT #{conditions.zip(names).map { |condition, name| periods_select(condition, name) }.join(', ')}
        FROM (#{visible_journals.to_sql}) #{Entry.table_name}
       GROUP BY work_package_id
    SQL
  end

  def periods_select(condition, name)
    filter = " FILTER (WHERE #{condition_sql(condition)})" if condition.present?

    "range_agg(validity_period)#{filter} AS #{name}"
  end

  def changes_sql(names) = names.flat_map { boundaries_selects(it, names) }.join(" UNION ALL ")

  def changes_interval_condition = sanitize("at > :from AND at <= :to", from: ticks.min, to: ticks.max)

  def boundaries_selects(name, names)
    deltas = ->(delta) { names.map { "#{it == name ? delta : 0} AS #{it}" }.join(", ") }

    [
      "SELECT lower(period) AS at, #{deltas.(1)} FROM periods, unnest(periods.#{name}) AS boundaries(period)",
      "SELECT upper(period) AS at, #{deltas.(-1)} FROM periods, unnest(periods.#{name}) AS boundaries(period) " \
      "WHERE NOT upper_inf(period)"
    ]
  end

  def condition_sql(condition)
    connection.unprepared_statement do
      connection.to_sql(Entry.unscoped.where(condition).where_clause.ast)
    end
  end

  def connection = journal_class.connection

  # Spreading last keeps the row-multiplying step off the visibility check.
  def ticked(scope)
    from(scope)
      .joins(ticks_join)
      .select("ticks.tick", "#{Entry.table_name}.*")
  end

  def merged_journals(columns)
    from(visible_journals)
      .select(:work_package_id, *columns, "unnest(range_agg(validity_period)) AS validity_period")
      .group(:work_package_id, *columns)
  end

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
