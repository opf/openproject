# frozen_string_literal: true

class AddIndexGoodJobsDequeueByQueue < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :good_jobs, %i[queue_name priority created_at],
              name: :index_good_jobs_dequeue_by_queue,
              order: { priority: "ASC NULLS LAST", created_at: :asc },
              where: "finished_at IS NULL AND locked_by_id IS NULL",
              algorithm: :concurrently,
              if_not_exists: true

    add_index :good_jobs, %i[queue_name priority scheduled_at],
              name: :index_good_jobs_dequeue_by_queue_scheduled_at,
              order: { priority: "ASC NULLS LAST", scheduled_at: :asc },
              where: "finished_at IS NULL AND locked_by_id IS NULL",
              algorithm: :concurrently,
              if_not_exists: true
  end
end
