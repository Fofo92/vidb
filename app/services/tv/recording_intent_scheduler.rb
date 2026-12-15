module Tv
  class RecordingIntentScheduler
    class LinkedScheduleMismatch < StandardError; end
    class ScheduledEpisodeDuplicate < StandardError; end
    class ProgrammeEnded < RecordingIntentScheduleAttributes::Unavailable; end

    class ReducedPaddingAvailable < StandardError
      attr_reader :proposal

      def initialize(message, proposal:)
        super(message)
        @proposal = proposal
      end
    end

    ERRORS = [
      RecordingIntentScheduleAttributes::Unavailable,
      KaffeineScheduleMatcher::AmbiguousMatch,
      LinkedScheduleMismatch,
      KaffeineScheduleManager::Error,
      KaffeineCommandRunner::CommandError,
      KaffeineScheduleParser::InvalidResponse,
      KaffeineScheduleLock::Busy,
      MultiplexCapacityGuard::Warning,
      ScheduledEpisodeDuplicate,
      ActiveRecord::RecordInvalid
    ].freeze

    def initialize(recording_intent:, client:, manager: nil, lock: KaffeineScheduleLock.new, padding: nil)
      @recording_intent = recording_intent
      @client = client
      @manager = manager || KaffeineScheduleManager.new(client:)
      @lock = lock
      @padding = padding
    end

    def call
      if @recording_intent.broadcast_observation.ended?
        raise ProgrammeEnded, "Ce programme est terminé et ne peut plus être programmé."
      end

      @lock.synchronize { schedule_under_lock }
    end

    private

    def schedule_under_lock
      link = KaffeineScheduleLink.find_by(recording_intent_id: @recording_intent.id)
      if link
        raise LinkedScheduleMismatch, "Cette capture est déjà programmée." if @padding

        return verified_link(link, schedule_attributes)
      end

      return apply_linked_padding if @padding.is_a?(Hash)

      apply_confirmed_padding
      create_or_adopt
    end

    def schedule_attributes
      RecordingIntentScheduleAttributes.new(recording_intent: @recording_intent).call
    end

    def apply_confirmed_padding
      return unless @padding

      before, after = @padding
      intent = @recording_intent
      unless intent.capture_override.blank? &&
             before.between?(0, intent.effective_padding_before_seconds) &&
             after.between?(0, intent.effective_padding_after_seconds)
        raise RecordingIntentScheduleAttributes::Unavailable, "Les marges ont changé. Reprends la programmation."
      end

      intent.assign_attributes(effective_padding_before_seconds: before, effective_padding_after_seconds: after)
    end

    def verified_link(link, attributes)
      schedule = @client.schedules.find { |entry| entry.key == link.kaffeine_key }
      expected = attributes.merge(name: link.name)
      matches_intent = schedule && KaffeineScheduleMatcher.new(schedules: [schedule]).find(expected)
      return schedule if schedule && link.matches?(schedule) && matches_intent

      raise LinkedScheduleMismatch, "linked Kaffeine schedule #{link.kaffeine_key} is missing or changed"
    end

    def create_or_adopt
      plan = RecordingSchedulePlan.new(recording_intent: @recording_intent, client: @client).call
      schedule = plan.already_scheduled? ? plan.existing_schedule : create_with_capacity_check(plan.attributes)
      origin = plan.already_scheduled? ? :preexisting : :created_by_vidb

      RecordingIntent.transaction do
        @recording_intent.save! if @padding
        KaffeineScheduleLink.attach!(recording_intent: @recording_intent, schedule:, origin:)
      end
      schedule
    end

    def create_with_capacity_check(attributes)
      schedules = @client.schedules
      check_duplicate!(schedules)
      MultiplexCapacityGuard.new(schedules:, attributes:).check!
      @manager.create(**attributes)
    rescue MultiplexCapacityGuard::Conflict => e
      raise if @padding || @recording_intent.capture_override.present?

      proposal = padding_plan(schedules, attributes)
      raise ReducedPaddingAvailable.new(e.message, proposal:)
    end

    def apply_linked_padding
      schedules = @client.schedules
      attributes = schedule_attributes
      check_duplicate!(schedules)
      proposal = padding_plan(schedules, attributes)
      raise ReducedPaddingAvailable.new("La proposition a changé.", proposal:) unless proposal == @padding

      RecordingPaddingAdjustment.new(intent: @recording_intent, client: @client, manager: @manager, attributes:)
                                .call(proposal.fetch("adjustment"), schedules)
    end

    def padding_plan(schedules, attributes)
      RecordingPaddingPlan.new(recording_intent: @recording_intent, schedules:, attributes:).call
    end

    def check_duplicate!(schedules)
      programme = @recording_intent.broadcast_observation
      existing = ScheduledEpisodeDuplicates.new(schedules:).call([programme])[programme.id]
      return unless existing

      label = ProgrammeDisplayName.call(programme)
      date = existing.programme_starts_at.in_time_zone("Europe/Paris").strftime("%d/%m à %H:%M")
      raise ScheduledEpisodeDuplicate, "#{label} est déjà programmé le #{date} (Kaffeine n° " \
                                       "#{existing.kaffeine_schedule_link.kaffeine_key})."
    end
  end
end
