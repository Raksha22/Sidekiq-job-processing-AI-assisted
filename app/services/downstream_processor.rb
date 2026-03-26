require "securerandom"

class DownstreamProcessor
  class TemporaryFailure < StandardError; end
  class PermanentFailure < StandardError; end
  class DataCorruption < StandardError; end

  def self.call(processing_request:)
    new(processing_request:).call
  end

  def initialize(processing_request:)
    @processing_request = processing_request
  end

  def call
    # Simulate variable latency from downstream services.
    sleep(rand(0.1..0.4))

    raise PermanentFailure, "bad amount" if processing_request.amount_cents > 10_000_000
    raise DataCorruption, "invalid currency format" unless processing_request.currency.match?(/\A[A-Z]{3}\z/)

    roll = rand
    raise TemporaryFailure, "downstream timeout" if roll < 0.2
    raise PermanentFailure, "downstream validation rejected payload" if roll < 0.25

    "ds-#{processing_request.id}-#{SecureRandom.hex(6)}"
  end

  private

  attr_reader :processing_request
end
