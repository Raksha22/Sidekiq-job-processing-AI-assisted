namespace :processing_requests do
  desc "Mark stale queued processing requests as failed (set DRY_RUN=1 to preview)"
  task cleanup_stale: :environment do
    total = ProcessingRequest.where(status: :queued, attempt_count: 0, started_at: nil).count
    puts "Found #{total} stale queued processing requests."

    if ENV["DRY_RUN"] == "1"
      puts "DRY_RUN=1 set, no records were updated."
      next
    end

    result = ProcessingRequestsMaintenance.cleanup_stale
    updated = result[:updated]
    puts "Updated #{updated} processing requests to failed."
  end

  desc "Batch enqueue queued requests (BATCH_SIZE=500 SLEEP_MS=100 DRY_RUN=1 optional)"
  task enqueue_queued: :environment do
    batch_size = ENV.fetch("BATCH_SIZE", "500").to_i
    sleep_ms = ENV.fetch("SLEEP_MS", "100").to_i
    dry_run = ENV["DRY_RUN"] == "1"

    total = ProcessingRequest.where(status: :queued).count
    puts "Found #{total} queued processing requests."
    puts "batch_size=#{batch_size} sleep_ms=#{sleep_ms} dry_run=#{dry_run}"
    if dry_run
      ProcessingRequest.where(status: :queued).in_batches(of: batch_size) do |relation|
        ids = relation.pluck(:id)
        puts "[DRY_RUN] would enqueue #{ids.size} ids (first=#{ids.first.inspect})"
      end
      puts "DRY_RUN complete."
      next
    end

    result = ProcessingRequestsMaintenance.enqueue_queued(batch_size: batch_size, sleep_ms: sleep_ms)
    puts "Done. Enqueued #{result[:enqueued]} jobs."
  end
end
