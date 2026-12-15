module Tv
  # Find the smallest reduction on one capture that preserves both programmes.
  class RecordingPaddingPlan
    def initialize(recording_intent:, schedules:, attributes:)
      @intent = recording_intent
      @schedules = schedules
      @attributes = attributes
    end

    def call
      proposal, failure = incoming_proposal
      choices = ([proposal] + linked_proposals).compact
      return choices.min_by { |choice| [choice.fetch("removed"), choice.fetch("adjusted_id")] } if choices.any?

      raise failure
    end

    private

    def incoming_proposal
      proposal = ReducedRecordingPadding.new(recording_intent: @intent, schedules: @schedules,
                                             attributes: @attributes).call
      seconds = removed(@intent, proposal)
      raise MultiplexCapacityGuard::Warning, "Le conflit a disparu. Relance la programmation." if seconds.zero?

      [proposal.merge("removed" => seconds, "adjusted_id" => @intent.id), nil]
    rescue MultiplexCapacityGuard::Warning => e
      [nil, e]
    end

    def linked_proposals
      keys = @schedules.select { |capture| overlaps_incoming?(capture) }.map(&:key)
      KaffeineScheduleLink.active.where(kaffeine_key: keys).includes(:recording_intent).filter_map do |link|
        linked_proposal(link)
      end
    end

    def overlaps_incoming?(capture)
      capture.starts_at < @intent.capture_ends_at &&
        @intent.capture_starts_at < capture.starts_at + capture.duration_seconds
    end

    def linked_proposal(link)
      capture = @schedules.find { |schedule| schedule.key == link.kaffeine_key }
      existing = link.recording_intent
      return unless adjustable?(link, existing, capture)

      others = @schedules.reject { |schedule| schedule.key == capture.key }
      change = reduced_linked_proposal(existing, capture, others)
      build_proposal(existing, capture, change)
    rescue MultiplexCapacityGuard::Warning
      nil
    end

    def adjustable?(link, existing, capture)
      capture&.repeat&.zero? && link.matches?(capture) && existing.status_selected? &&
        existing.capture_override.blank? && adjustable_window?(existing, capture)
    end

    def adjustable_window?(existing, capture)
      existing.capture_starts_at == capture.starts_at &&
        existing.capture_ends_at == capture.starts_at + capture.duration_seconds &&
        capture.starts_at > Time.current + KaffeineScheduleManager::REPLACEMENT_GUARD_SECONDS
    end

    def reduced_linked_proposal(existing, capture, others)
      incoming = KaffeineSchedule.new(**@attributes, key: nil, non_inactive: false)
      attributes = RecordingScheduleCorrectionAttributes.attributes(capture)
      change = ReducedRecordingPadding.new(recording_intent: existing, schedules: others + [incoming],
                                           attributes:).call
      adjusted = capture.with(starts_at: Time.iso8601(change.fetch("starts_at")),
                              duration_seconds: duration(change))
      MultiplexCapacityGuard.new(schedules: others + [adjusted], attributes: @attributes).check!
      change
    end

    def duration(change)
      Time.iso8601(change.fetch("ends_at")).to_i - Time.iso8601(change.fetch("starts_at")).to_i
    end

    def build_proposal(existing, capture, change)
      {
        "intent_id" => @intent.id, "title" => @attributes.fetch(:name),
        "before" => @intent.effective_padding_before_seconds, "after" => @intent.effective_padding_after_seconds,
        "starts_at" => @intent.capture_starts_at.iso8601, "ends_at" => @intent.capture_ends_at.iso8601,
        "removed" => removed(existing, change), "adjusted_id" => existing.id,
        "adjustment" => change.merge("key" => capture.key, "old_starts_at" => existing.capture_starts_at.iso8601,
                                     "old_ends_at" => existing.capture_ends_at.iso8601)
      }
    end

    def removed(intent, change)
      intent.effective_padding_before_seconds + intent.effective_padding_after_seconds -
        change.fetch("before") - change.fetch("after")
    end
  end
end
