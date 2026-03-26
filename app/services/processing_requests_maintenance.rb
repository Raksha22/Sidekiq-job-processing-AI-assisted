class ProcessingRequestsMaintenance
  def self.cleanup_stale
    scope = ProcessingRequest.where(
      status: :queued,
      attempt_count: 0,
      started_at: nil
    )
    total = scope.count

    updated = scope.update_all(
      status: ProcessingRequest.statuses[:failed],
      last_error: "stale queued during redis downtime",
      finished_at: Time.current,
      updated_at: Time.current
    )

    { total: total, updated: updated }
  end

  def self.enqueue_queued(batch_size: 500, sleep_ms: 100)
    scope = ProcessingRequest.where(status: :queued)
    total = scope.count
    enqueued = 0

    scope.in_batches(of: batch_size) do |relation|
      relation.pluck(:id).each do |id|
        ProcessProcessingRequestWorker.perform_async(id)
        enqueued += 1
      end
      sleep(sleep_ms / 1000.0) if sleep_ms.positive?
    end

    { total: total, enqueued: enqueued }
  end
end
