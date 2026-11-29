require "test_helper"

module Tv
  class RecordingIntentSchedulerTest < ActiveSupport::TestCase
    class FakeClient
      attr_reader :created

      def initialize(entries: [])
        @entries = entries
        @created = []
      end

      def schedules
        @entries
      end

      def create_schedule(**attributes)
        @created << attributes
        @entries << KaffeineSchedule.new(key: 619, **attributes, non_inactive: false)
        619
      end
    end

    setup do
      source = GuideSource.create!(name: "xml_tv_fr", display_name: "XML TV Fr")
      channel = Channel.create!(display_name: "France 3", kaffeine_name: "F3 Paris Ile-de-France")
      guide_channel = source.guide_channels.create!(external_id: "France3.fr", channel:)
      observation = guide_channel.broadcast_observations.create!(
        fingerprint: "a" * 64,
        starts_at: Time.utc(2030, 1, 1, 18),
        ends_at: Time.utc(2030, 1, 1, 19, 30),
        titles: [{ "value" => "Le film", "language" => "fr" }]
      )
      @intent = RecordingIntent.create!(broadcast_observation: observation)
    end

    test "creates and verifies a missing schedule" do
      client = FakeClient.new

      schedule = scheduler(client).call

      assert_equal 619, schedule.key
      assert_equal [expected_attributes], client.created
      assert_equal 619, @intent.reload.kaffeine_schedule_link.kaffeine_key
      assert @intent.kaffeine_schedule_link.origin_created_by_vidb?
    end

    test "does not contact Kaffeine for an ended programme" do
      client = FakeClient.new
      travel_to @intent.broadcast_observation.ends_at do
        assert_raises(RecordingIntentScheduleAttributes::Unavailable) { scheduler(client).call }
        assert_empty client.created
        assert_nil @intent.reload.kaffeine_schedule_link
      end
    end

    test "reuses an identical schedule without creating another" do
      existing = KaffeineSchedule.new(key: 618, **expected_attributes, non_inactive: false)
      client = FakeClient.new(entries: [existing])

      assert_equal existing, scheduler(client).call
      assert_empty client.created
      assert_equal 618, @intent.reload.kaffeine_schedule_link.kaffeine_key
      assert @intent.kaffeine_schedule_link.origin_preexisting?
    end

    test "refuses an ambiguous match without creating another" do
      first = KaffeineSchedule.new(key: 618, **expected_attributes, non_inactive: false)
      second = KaffeineSchedule.new(key: 619, **expected_attributes, non_inactive: false)
      client = FakeClient.new(entries: [first, second])

      assert_raises(KaffeineScheduleMatcher::AmbiguousMatch) { scheduler(client).call }
      assert_empty client.created
    end

    test "rejects a fifth multiplex even when existing captures share a multiplex" do
      client = FakeClient.new(entries: [
        concurrent(101, "Gulli"),
        concurrent(102, "T18"),
        concurrent(103, "Arte"),
        concurrent(104, "TF1"),
        concurrent(105, "RMC STORY")
      ])

      error = assert_raises(MultiplexCapacityGuard::Warning) { scheduler(client).call }

      assert_match(/5 multiplex pour 4 tuners/, error.message)
      assert_match(/même sans marge/, error.message)
      assert_empty client.created
      assert_nil @intent.reload.kaffeine_schedule_link
    end

    test "proposes a smaller margin and creates the capture only after confirmation" do
      @intent.update!(requested_padding_before_seconds: 900, effective_padding_before_seconds: 900,
                      requested_padding_after_seconds: 900, effective_padding_after_seconds: 900)
      entries = ["Gulli", "Arte", "TF1", "RMC STORY"].each_with_index.map do |channel, index|
        concurrent(101 + index, channel).with(starts_at: Time.utc(2030, 1, 1, 17), duration_seconds: 3000)
      end
      client = FakeClient.new(entries:)

      error = assert_raises(RecordingIntentScheduler::ReducedPaddingAvailable) { scheduler(client).call }

      assert_equal [600, 900], error.proposal.values_at("before", "after")
      assert_empty client.created
      assert_equal 900, @intent.reload.effective_padding_before_seconds

      schedule = RecordingIntentScheduler.new(recording_intent: @intent, client:, padding: [600, 900]).call

      assert_equal Time.utc(2030, 1, 1, 17, 50), schedule.starts_at
      assert_equal 6900, schedule.duration_seconds
      assert_equal 600, @intent.reload.effective_padding_before_seconds
      assert_equal 900, @intent.requested_padding_before_seconds
    end

    test "allows four multiplexes when two recordings share one" do
      client = FakeClient.new(entries: [
        concurrent(101, "Gulli"),
        concurrent(102, "T18"),
        concurrent(103, "Arte"),
        concurrent(104, "TF1")
      ])

      assert_equal 619, scheduler(client).call.key
    end

    test "rejects a programmed episode on another day and channel" do
      @intent.broadcast_observation.update!(
        titles: [{ "value" => "9-1-1", "language" => "fr" }],
        episode_numbers: [{ "system" => "xmltv_ns", "value" => "3.3." }]
      )
      other_channel = Channel.create!(display_name: "6Ter", kaffeine_name: "6Ter")
      guide_channel = @intent.broadcast_observation.guide_channel.guide_source
                             .guide_channels.create!(external_id: "6Ter.fr", channel: other_channel)
      other = guide_channel.broadcast_observations.create!(
        fingerprint: "b" * 64,
        starts_at: Time.utc(2030, 1, 2, 18),
        ends_at: Time.utc(2030, 1, 2, 19),
        titles: @intent.broadcast_observation.titles,
        episode_numbers: @intent.broadcast_observation.episode_numbers
      )
      selected = RecordingIntent.create!(broadcast_observation: other)
      attributes = RecordingIntentScheduleAttributes.new(recording_intent: selected).call
      scheduled = KaffeineSchedule.new(key: 700, **attributes, non_inactive: false)
      KaffeineScheduleLink.attach!(recording_intent: selected, schedule: scheduled, origin: :created_by_vidb)
      client = FakeClient.new(entries: [scheduled])

      error = assert_raises(RecordingIntentScheduler::ScheduledEpisodeDuplicate) { scheduler(client).call }

      assert_match(/9-1-1.*déjà programmé/, error.message)
      assert_empty client.created
      assert_nil @intent.reload.kaffeine_schedule_link
    end

    test "does not reject a stale Kaffeine link for the same episode" do
      @intent.broadcast_observation.update!(
        episode_numbers: [{ "system" => "xmltv_ns", "value" => "3.3." }]
      )
      other = @intent.broadcast_observation.guide_channel.broadcast_observations.create!(
        fingerprint: "b" * 64, starts_at: Time.utc(2030, 1, 2, 18),
        ends_at: Time.utc(2030, 1, 2, 19),
        titles: @intent.broadcast_observation.titles,
        episode_numbers: @intent.broadcast_observation.episode_numbers
      )
      selected = RecordingIntent.create!(broadcast_observation: other)
      attributes = RecordingIntentScheduleAttributes.new(recording_intent: selected).call
      scheduled = KaffeineSchedule.new(key: 700, **attributes, non_inactive: false)
      KaffeineScheduleLink.attach!(recording_intent: selected, schedule: scheduled, origin: :created_by_vidb)
      client = FakeClient.new

      assert_equal 619, scheduler(client).call.key
    end

    test "warns about an unknown overlapping Kaffeine channel" do
      client = FakeClient.new(entries: [concurrent(101, "Chaîne inconnue")])

      assert_raises(MultiplexCapacityGuard::Warning) { scheduler(client).call }
      assert_empty client.created
    end

    test "refuses a cancelled intent without creating a schedule" do
      @intent.update!(status: "cancelled")
      client = FakeClient.new

      assert_raises(RecordingIntentScheduleAttributes::Unavailable) { scheduler(client).call }
      assert_empty client.created
    end

    test "reuses a linked schedule without creating another" do
      client = FakeClient.new
      first = scheduler(client).call

      assert_equal first, scheduler(client).call
      assert_equal 1, client.created.length
      assert_equal 1, KaffeineScheduleLink.where(recording_intent: @intent).count
    end

    test "keeps an existing linked title-only schedule after an episode is identified" do
      client = FakeClient.new
      original_schedule = scheduler(client).call
      @intent.broadcast_observation.update!(
        episode_numbers: [{ "system" => "xmltv_ns", "value" => "10.4." }]
      )

      assert_equal original_schedule, scheduler(client).call
      assert_equal 1, client.created.length
      assert_equal original_schedule.key, @intent.reload.kaffeine_schedule_link.kaffeine_key
    end

    test "refuses a linked schedule missing from Kaffeine" do
      client = FakeClient.new
      scheduler(client).call
      client.schedules.clear

      assert_raises(RecordingIntentScheduler::LinkedScheduleMismatch) { scheduler(client).call }
      assert_equal 1, client.created.length
    end

    test "refuses a changed linked schedule" do
      client = FakeClient.new
      scheduler(client).call
      client.schedules[0] = client.schedules.fetch(0).with(channel: "TF1")

      assert_raises(RecordingIntentScheduler::LinkedScheduleMismatch) { scheduler(client).call }
      assert_equal 1, client.created.length
    end

    test "adopts an existing schedule whose key belonged to a finished recording" do
      observation = @intent.broadcast_observation.guide_channel.broadcast_observations.create!(
        fingerprint: "c" * 64, starts_at: Time.utc(2020, 1, 1, 12),
        ends_at: Time.utc(2020, 1, 1, 13)
      )
      old_intent = RecordingIntent.create!(broadcast_observation: observation)
      old_schedule = KaffeineSchedule.new(
        key: 618, name: "NCIS", channel: "CSTAR", starts_at: old_intent.capture_starts_at,
        duration_seconds: 4800, repeat: 0, non_inactive: false
      )
      old_link = KaffeineScheduleLink.attach!(
        recording_intent: old_intent, schedule: old_schedule, origin: :created_by_vidb
      )
      existing = KaffeineSchedule.new(key: 618, **expected_attributes, non_inactive: false)
      client = FakeClient.new(entries: [existing])

      assert_equal existing, scheduler(client).call
      assert_empty client.created
      assert old_link.reload.retired?
      assert @intent.reload.kaffeine_schedule_link.origin_preexisting?
      assert_equal 618, @intent.kaffeine_schedule_link.kaffeine_key
    end

    private

    def scheduler(client)
      RecordingIntentScheduler.new(recording_intent: @intent, client:)
    end

    def concurrent(key, channel)
      KaffeineSchedule.new(
        key:, name: "Autre émission", channel:,
        starts_at: Time.utc(2030, 1, 1, 18),
        duration_seconds: 3600, repeat: 0, non_inactive: false
      )
    end

    def expected_attributes
      {
        name: "Le film",
        channel: "F3 Paris Ile-de-France",
        starts_at: Time.utc(2030, 1, 1, 17, 50),
        duration_seconds: 6600,
        repeat: 0
      }
    end
  end
end
