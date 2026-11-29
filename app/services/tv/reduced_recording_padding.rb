module Tv
  class ReducedRecordingPadding
    def initialize(recording_intent:, schedules:, attributes:)
      @intent = recording_intent
      @schedules = schedules
      @attributes = attributes
    end

    def call
      check!(@intent.programme_starts_at, @intent.programme_ends_at)
      capture_start, capture_end = reduced_window
      {
        "intent_id" => @intent.id, "title" => @attributes.fetch(:name),
        "before" => (@intent.programme_starts_at - capture_start).to_i,
        "after" => (capture_end - @intent.programme_ends_at).to_i,
        "starts_at" => capture_start.iso8601, "ends_at" => capture_end.iso8601
      }
    rescue MultiplexCapacityGuard::Conflict => e
      raise MultiplexCapacityGuard::Warning, "#{e.message} Le conflit subsiste même sans marge."
    end

    private

    def reduced_window
      capture_start = @intent.capture_starts_at
      capture_end = @intent.capture_ends_at
      while (conflict = conflict_for(capture_start, capture_end))
        if conflict.ends_at <= @intent.programme_starts_at
          capture_start = conflict.ends_at
        else
          capture_end = conflict.starts_at
        end
      end
      [capture_start, capture_end]
    end

    def conflict_for(starts_at, ends_at)
      check!(starts_at, ends_at)
      nil
    rescue MultiplexCapacityGuard::Conflict => e
      e
    end

    def check!(starts_at, ends_at)
      attributes = @attributes.merge(starts_at:, duration_seconds: (ends_at - starts_at).to_i)
      MultiplexCapacityGuard.new(schedules: @schedules, attributes:).check!
    end
  end
end
