Sidekiq.configure_server do |config|
  config.redis = { url: ENV.fetch("REDIS_URL", "redis://127.0.0.1:6379/0") }

  require "sidekiq/cron/job"

  Sidekiq::Cron::Job.load_from_hash!(
    "processing_requests_cleanup_stale" => {
      "class" => "ProcessingRequestsMaintenanceWorker",
      "cron" => "*/15 * * * *",
      "args" => [ "cleanup_stale" ],
      "queue" => "maintenance"
    },
    "processing_requests_enqueue_queued" => {
      "class" => "ProcessingRequestsMaintenanceWorker",
      "cron" => "*/5 * * * *",
      "args" => [ "enqueue_queued", { "batch_size" => 500, "sleep_ms" => 50 } ],
      "queue" => "maintenance"
    }
  )
end

Sidekiq.configure_client do |config|
  config.redis = { url: ENV.fetch("REDIS_URL", "redis://127.0.0.1:6379/0") }
end
