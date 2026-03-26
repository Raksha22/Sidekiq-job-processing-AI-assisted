require "digest"

module Api
  module V1
    class ProcessingRequestsController < ApplicationController
      rescue_from ActionController::ParameterMissing, with: :render_bad_request
      rescue_from ActiveRecord::RecordInvalid, with: :render_unprocessable

      def create
        key = request.headers["Idempotency-Key"].to_s.strip
        return render json: { error: "missing Idempotency-Key header" }, status: :bad_request if key.blank?

        attrs = create_params
        checksum = checksum_for(attrs)

        processing_request = ProcessingRequest.find_by(idempotency_key: key)
        if processing_request
          return render_conflict_for_key_reuse(processing_request, checksum) if processing_request.payload_checksum != checksum
          return render_existing(processing_request)
        end

        processing_request = ProcessingRequest.create!(
          idempotency_key: key,
          payload_checksum: checksum,
          client_reference: attrs[:client_reference],
          amount_cents: attrs[:amount_cents],
          currency: attrs[:currency].upcase,
          status: :queued
        )
        ProcessProcessingRequestJob.perform_later(processing_request.id)

        render json: serialized_request(processing_request), status: :created
      rescue ActiveRecord::RecordNotUnique
        retry_lookup_after_race(key, checksum)
      rescue StandardError => e
        Rails.logger.error(event: "request.create.error", message: e.message, idempotency_key: key)
        render json: { error: "internal error" }, status: :internal_server_error
      end

      def show
        request_record = ProcessingRequest.find(params[:id])
        render json: serialized_request(request_record), status: :ok
      rescue ActiveRecord::RecordNotFound
        render json: { error: "not found" }, status: :bad_request
      end

      def cancel
        request_record = ProcessingRequest.find(params[:id])

        request_record.with_lock do
          request_record.reload
          if request_record.succeeded? || request_record.failed? || request_record.cancelled?
            render json: { error: "request already finalized", status: request_record.status }, status: :conflict
            return
          end

          request_record.update!(
            cancel_requested_at: Time.current,
            status: :cancelled,
            finished_at: Time.current,
            last_error: "cancelled by user"
          )
        end

        Rails.logger.info(event: "request.cancelled", processing_request_id: request_record.id)
        render json: serialized_request(request_record), status: :ok
      rescue ActiveRecord::RecordNotFound
        render json: { error: "not found" }, status: :bad_request
      rescue StandardError => e
        Rails.logger.error(event: "request.cancel.error", message: e.message, processing_request_id: params[:id])
        render json: { error: "internal error" }, status: :internal_server_error
      end

      private

      def create_params
        params.require(:request).permit(:client_reference, :amount_cents, :currency).tap do |p|
          if p[:client_reference].blank? || p[:currency].blank? || p[:amount_cents].blank?
            raise ActionController::ParameterMissing, "client_reference, amount_cents, and currency are required"
          end
        end
      end

      def serialized_request(record)
        {
          id: record.id,
          idempotency_key: record.idempotency_key,
          client_reference: record.client_reference,
          amount_cents: record.amount_cents,
          currency: record.currency,
          status: record.status,
          attempt_count: record.attempt_count,
          downstream_reference: record.downstream_reference,
          last_error: record.last_error,
          created_at: record.created_at,
          updated_at: record.updated_at
        }
      end

      def checksum_for(attrs)
        Digest::SHA256.hexdigest(
          "#{attrs[:client_reference]}|#{attrs[:amount_cents]}|#{attrs[:currency].to_s.upcase}"
        )
      end

      def render_existing(record)
        code = (record.queued? || record.processing?) ? :accepted : :ok
        render json: serialized_request(record), status: code
      end

      def retry_lookup_after_race(key, checksum)
        existing = ProcessingRequest.find_by(idempotency_key: key)
        return render json: { error: "internal error" }, status: :internal_server_error unless existing

        if existing.payload_checksum != checksum
          return render json: { error: "idempotency key already used with different payload" }, status: :conflict
        end

        render_existing(existing)
      end

      def render_conflict_for_key_reuse(record, checksum)
        Rails.logger.warn(
          event: "request.idempotency.conflict",
          processing_request_id: record.id,
          expected_checksum: record.payload_checksum,
          received_checksum: checksum
        )
        render json: { error: "idempotency key already used with different payload" }, status: :conflict
      end

      def render_bad_request(error)
        render json: { error: error.message }, status: :bad_request
      end

      def render_unprocessable(error)
        render json: { error: error.record.errors.full_messages.join(", ") }, status: :bad_request
      end
    end
  end
end
