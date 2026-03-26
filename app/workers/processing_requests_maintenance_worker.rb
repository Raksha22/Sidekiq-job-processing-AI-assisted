class ProcessingRequestsMaintenanceWorker
  include Sidekiq::Worker

  sidekiq_options queue: :maintenance, retry: 2

  def perform(task_name, options = {})
    case task_name
    when "cleanup_stale"
      result = ProcessingRequestsMaintenance.cleanup_stale
      Rails.logger.info(event: "maintenance.cleanup_stale", total: result[:total], updated: result[:updated])
    when "enqueue_queued"
      batch_size = options.fetch("batch_size", 500).to_i
      sleep_ms = options.fetch("sleep_ms", 100).to_i
      result = ProcessingRequestsMaintenance.enqueue_queued(batch_size: batch_size, sleep_ms: sleep_ms)
      Rails.logger.info(event: "maintenance.enqueue_queued", total: result[:total], enqueued: result[:enqueued])
    else
      Rails.logger.warn(event: "maintenance.unknown_task", task_name: task_name)
    end
  end
end
