class ProcessProcessingRequestJob < ApplicationJob
  queue_as :default

  retry_on DownstreamProcessor::TemporaryFailure, wait: :exponentially_longer, attempts: 4
  discard_on DownstreamProcessor::PermanentFailure
  discard_on DownstreamProcessor::DataCorruption

  def perform(processing_request_id)
    request = ProcessingRequest.find(processing_request_id)
    return if request.succeeded? || request.failed? || request.cancelled?

    request.with_lock do
      request.reload
      return if request.succeeded? || request.failed? || request.cancelled?

      if request.cancel_requested_at.present?
        request.update!(
          status: :cancelled,
          finished_at: Time.current,
          last_error: "cancelled by user"
        )
        Rails.logger.info(log_event("request.cancelled.before_start", request))
        return
      end

      request.update!(
        status: :processing,
        started_at: request.started_at || Time.current,
        attempt_count: request.attempt_count + 1
      )
    end

    started_monotonic = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    downstream_reference = DownstreamProcessor.call(processing_request: request)
    duration_ms = elapsed_ms(started_monotonic)

    request.with_lock do
      request.reload
      if request.cancel_requested_at.present?
        request.update!(
          status: :cancelled,
          finished_at: Time.current,
          last_error: "cancelled by user after processing"
        )
        Rails.logger.warn(log_event("request.cancelled.after_processing", request).merge(duration_ms: duration_ms))
        return
      end

      request.update!(
        status: :succeeded,
        downstream_reference: downstream_reference,
        finished_at: Time.current,
        last_error: nil
      )
    end

    Rails.logger.info(log_event("request.succeeded", request).merge(duration_ms: duration_ms))
  rescue DownstreamProcessor::TemporaryFailure => e
    mark_retryable_error(request_id: processing_request_id, message: e.message)
    raise
  rescue DownstreamProcessor::PermanentFailure, DownstreamProcessor::DataCorruption => e
    mark_non_retryable_error(request_id: processing_request_id, message: e.message)
    raise
  rescue StandardError => e
    mark_retryable_error(request_id: processing_request_id, message: "unexpected: #{e.class} #{e.message}")
    raise
  end

  private

  def mark_retryable_error(request_id:, message:)
    ProcessingRequest.where(id: request_id).update_all(
      status: ProcessingRequest.statuses[:queued],
      last_error: message,
      updated_at: Time.current
    )
  end

  def mark_non_retryable_error(request_id:, message:)
    ProcessingRequest.where(id: request_id).update_all(
      status: ProcessingRequest.statuses[:failed],
      last_error: message,
      finished_at: Time.current,
      updated_at: Time.current
    )
  end

  def elapsed_ms(started_monotonic)
    ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_monotonic) * 1000).round
  end

  def log_event(name, request)
    {
      event: name,
      processing_request_id: request.id,
      idempotency_key: request.idempotency_key,
      status: request.status,
      attempt_count: request.attempt_count
    }
  end
end
