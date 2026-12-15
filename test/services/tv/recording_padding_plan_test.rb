require 'test_helper'

module Tv
  class RecordingPaddingPlanTest < ActiveSupport::TestCase
    test 'the same five minutes are removed from TF1 in both selection orders' do
      arte = intent('Arte', 55, 85)
      tf1 = intent('TF1', 70, 180)
      others = [
        capture('NOVO19', 0, 60, key: 10),
        capture('France 4', 45, 205, key: 11),
        capture('TF1 Séries Films', 55, 130, key: 12)
      ]

      first = plan(tf1, others + [linked_capture(arte, key: 13)])
      assert_equal [600, 900], first.values_at('before', 'after')
      assert_nil first['adjustment']

      second = plan(arte, others + [linked_capture(tf1, key: 14)])
      assert_equal [900, 900], second.values_at('before', 'after')
      assert_equal [tf1.id, 600, 900], second.fetch('adjustment').values_at('intent_id', 'before', 'after')
    end

    private

    def intent(name, start, finish)
      source = GuideSource.find_or_create_by!(name: 'padding_plan_test') { |item| item.display_name = 'Test' }
      channel = Channel.create!(display_name: name, kaffeine_name: name)
      observation = source.guide_channels.create!(external_id: name, channel:).broadcast_observations.create!(
        fingerprint: Digest::SHA256.hexdigest(name), starts_at: hour(start), ends_at: hour(finish),
        titles: [{ 'value' => name, 'language' => 'fr' }]
      )
      RecordingIntent.create!(broadcast_observation: observation)
    end

    def capture(name, start, finish, key:)
      KaffeineSchedule.new(key:, name:, channel: name, starts_at: hour(start),
                           duration_seconds: (finish - start) * 60, repeat: 0, non_inactive: false)
    end

    def hour(minutes)
      Time.utc(2035, 1, 1, 20) + minutes.minutes
    end

    def linked_capture(intent, key:)
      attributes = RecordingIntentScheduleAttributes.new(recording_intent: intent).call
      KaffeineSchedule.new(**attributes, key:, non_inactive: false).tap do |schedule|
        KaffeineScheduleLink.attach!(recording_intent: intent, schedule:, origin: :created_by_vidb)
      end
    end

    def plan(intent, schedules)
      attributes = RecordingIntentScheduleAttributes.new(recording_intent: intent).call
      RecordingPaddingPlan.new(recording_intent: intent, schedules:, attributes:).call
    end
  end
end
