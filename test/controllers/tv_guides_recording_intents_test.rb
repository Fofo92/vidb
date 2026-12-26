require "test_helper"
require "minitest/mock"
require "tmpdir"

class TvGuidesRecordingIntentsTest <
    ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    sign_in User.create!(
      email: "tv-guide-recording@example.com",
      password: "password"
    )

    @source = create_source
    guide_channel = create_guide_channel
    guide_import = create_successful_import
    @programme = create_programme(guide_channel, guide_import)
  end

  test "offers to select an unselected programme" do
    get tv_guide_url, params: guide_params

    assert_response :success
    assert_scroll_restoration_hook
    assert_select "#{programme_selector('unselected')}[data-tv-guide-acquisition-tone='recommended']", count: 0
    assert_select '.tv-guide-acquisition-legend', text: /Vert.*Orange/m
    assert_select "#{programme_selector('unselected')} > [data-tv-guide-acquisition-dot]", count: 0
    assert_select "#{programme_selector('unselected')} [data-tv-guide-acquisition-advice]", count: 0

    assert_select programme_selector("unselected") do
      assert_select(
        "form[action='#{tv_recording_intents_path}']" \
        "[method='post']"
      ) do
        assert_select(
          "input[name='broadcast_observation_id']" \
          "[value='#{@programme.id}']"
        )
        assert_select(
          "button[data-tv-guide-recording-toggle]" \
          "[aria-label*='Sélectionner']",
          count: 1
        )
      end
      assert_information_button
    end
  end

  test "uses the same episode name as the recording and Kaffeine" do
    @programme.update!(
      episode_numbers: [{ "system" => "xmltv_ns", "value" => "2.7." }],
      subtitles: [{ "value" => "Le départ", "language" => "fr" }]
    )

    get tv_guide_url, params: guide_params

    assert_select "#{programme_selector('unselected')} [data-tv-guide-title]",
                  text: "Film du soir - S03 E08 - Le départ"
  end

  test "marks a rerun only after a previous recording was verified" do
    @programme.update!(episode_numbers: [{ "system" => "xmltv_ns", "value" => "2.7." }])
    previous = @programme.guide_channel.broadcast_observations.create!(
      fingerprint: "c" * 64,
      starts_at: Time.utc(2026, 9, 25, 18),
      ends_at: Time.utc(2026, 9, 25, 19, 30),
      titles: @programme.titles,
      episode_numbers: @programme.episode_numbers
    )
    intent = Tv::RecordingIntentSelector.new(broadcast_observation: previous).call
    schedule = Tv::KaffeineSchedule.new(
      key: 970, name: "Film du soir - S03 E08", channel: "France 2",
      starts_at: intent.capture_starts_at,
      duration_seconds: (intent.capture_ends_at - intent.capture_starts_at).to_i,
      repeat: 0, non_inactive: false
    )
    Tv::KaffeineScheduleLink.attach!(recording_intent: intent, schedule:, origin: :created_by_vidb)

    get tv_guide_url, params: guide_params
    assert_select "#{programme_selector('unselected')} [data-tv-guide-previous-recording]", count: 0

    intent.update!(recording_verified_at: Time.utc(2026, 9, 26, 12))
    get tv_guide_url, params: guide_params

    assert_select "#{programme_selector('unselected')} [data-tv-guide-previous-recording]",
                  text: /Déjà enregistré/
    assert_select "#{programme_selector('unselected')} [data-tv-guide-previous-recording-detail]",
                  text: /25\/09\/2026/
    assert_select "#{programme_selector('unselected')} form[action='#{tv_recording_intents_path}']"
  end

  test "does not confuse a different episode with a verified recording" do
    @programme.update!(episode_numbers: [{ "system" => "xmltv_ns", "value" => "2.8." }])
    previous = @programme.guide_channel.broadcast_observations.create!(
      fingerprint: "c" * 64,
      starts_at: Time.utc(2026, 9, 25, 18),
      ends_at: Time.utc(2026, 9, 25, 19, 30),
      titles: @programme.titles,
      episode_numbers: [{ "system" => "xmltv_ns", "value" => "2.7." }]
    )
    Tv::RecordingIntentSelector.new(broadcast_observation: previous).call
      .update!(recording_verified_at: Time.utc(2026, 9, 26, 12))

    get tv_guide_url, params: guide_params

    assert_select "#{programme_selector('unselected')} [data-tv-guide-previous-recording]", count: 0
  end

  test "marks an episode already programmed for another day" do
    travel_to Time.utc(2026, 9, 27, 12) do
      @programme.update!(episode_numbers: [{ "system" => "xmltv_ns", "value" => "3.3." }])
      other = @programme.guide_channel.broadcast_observations.create!(
        fingerprint: "d" * 64,
        starts_at: Time.utc(2026, 10, 1, 16),
        ends_at: Time.utc(2026, 10, 1, 17),
        titles: @programme.titles,
        episode_numbers: @programme.episode_numbers
      )
      intent = Tv::RecordingIntentSelector.new(broadcast_observation: other).call
      schedule = Tv::KaffeineSchedule.new(
        key: 999, name: "Film du soir - S04 E04", channel: "France 2",
        starts_at: intent.capture_starts_at,
        duration_seconds: (intent.capture_ends_at - intent.capture_starts_at).to_i,
        repeat: 0, non_inactive: false
      )
      Tv::KaffeineScheduleLink.attach!(recording_intent: intent, schedule:, origin: :created_by_vidb)

      get tv_guide_url, params: guide_params

      assert_select "#{programme_selector('unselected')} [data-tv-guide-scheduled-duplicate]",
                    text: /Déjà programmé/
      assert_select "#{programme_selector('unselected')} [data-tv-guide-scheduled-duplicate-detail]",
                    text: /Kaffeine n° 999/
      assert_select "#{programme_selector('unselected')} > [data-tv-guide-acquisition-dot]", count: 0
    end
  end

  test "offers one click scheduling for an unselected linked channel" do
    @programme.guide_channel.channel.update!(kaffeine_name: "France 2")

    get tv_guide_url, params: guide_params

    assert_select programme_selector("unselected") do
      assert_select "button[data-tv-guide-recording-toggle]" \
                    "[aria-label*='Programmer'][aria-label*='Kaffeine']"
      assert_select "form button[data-tv-guide-information]", count: 0
    end
  end

  test "offers to cancel a selected programme" do
    intent = Tv::RecordingIntentSelector.new(
      broadcast_observation: @programme
    ).call

    get tv_guide_url, params: guide_params

    assert_response :success
    assert_selected_programme(intent)
    assert_select "#{programme_selector('selected')} > [data-tv-guide-acquisition-dot]", count: 0
  end

  test "offers Kaffeine scheduling from the guide when the channel is linked" do
    channel = @programme.guide_channel.channel
    channel.update!(kaffeine_name: "France 2")
    intent = Tv::RecordingIntentSelector.new(broadcast_observation: @programme).call

    get tv_guide_url, params: guide_params

    assert_select programme_selector("selected") do
      assert_select "button[data-tv-guide-recording-toggle][aria-label*='Annuler']"
    end
    assert_select "form[action='#{tv_recording_intent_schedule_path(intent)}']" do
      assert_select "input[name='return_to'][value='guide']"
      assert_select "input[name='date'][value='2026-09-27']"
      assert_select "button[type='submit'][aria-label='Programmer dans Kaffeine']",
                    text: "Kaffeine"
    end
  end

  test "shows only the Kaffeine number on a confirmed programme" do
    intent = Tv::RecordingIntentSelector.new(broadcast_observation: @programme).call
    schedule = Tv::KaffeineSchedule.new(
      key: 986,
      name: "Film du soir",
      channel: "France 2",
      starts_at: intent.capture_starts_at,
      duration_seconds: (intent.capture_ends_at - intent.capture_starts_at).to_i,
      repeat: 0,
      non_inactive: false
    )
    Tv::KaffeineScheduleLink.attach!(recording_intent: intent, schedule:, origin: :created_by_vidb)

    get tv_guide_url, params: guide_params

    assert_select "#{programme_selector('selected')} [data-tv-guide-schedule]" \
                  "[aria-label*='numéro 986']", text: /986/
    assert_equal "986", css_select("[data-tv-guide-schedule]").first.text.strip
    assert_select "#{programme_selector('selected')} > [data-tv-guide-acquisition-dot]", count: 0
  end

  test "shows an episode numbering alert on the replacement programme" do
    prepare_future_alert
    @programme.update!(
      titles: [{ "value" => "Meurtres à... - Saison 9", "language" => "fr" }],
      subtitles: [{ "value" => "Meurtres à Amiens", "language" => "fr" }],
      episode_numbers: [{ "system" => "xmltv_ns", "value" => "8.0." }]
    )
    intent = Tv::RecordingIntentSelector.new(broadcast_observation: @programme).call
    link_for(intent, name: Tv::ProgrammeDisplayName.call(@programme))
    current = replace_guide(episode_numbers: [{ "system" => "xmltv_ns", "value" => "8.10." }])

    get tv_guide_url, params: guide_params

    assert_response :success
    assert_select "[data-tv-guide-programme='#{current.id}'] [data-tv-guide-refresh-alert]",
                  text: /!/, count: 1
    assert_select "[data-tv-guide-programme='#{current.id}'][data-tv-guide-recording-status='selected']"
    assert_select "[data-tv-guide-programme='#{current.id}'] .tv-guide-refresh-alert-detail",
                  text: /Intitulé Kaffeine différent/
    assert_select "[data-tv-guide-programme='#{current.id}'] .tv-guide-refresh-alert-detail",
                  text: /Ancien guide \(Kaffeine\) : Meurtres à\.\.\. - Saison 9 - S09 E01 - Meurtres à Amiens/
    assert_select "[data-tv-guide-programme='#{current.id}'] .tv-guide-refresh-alert-detail",
                  text: /Nouveau guide : Meurtres à\.\.\. - S09 E11 - Meurtres à Amiens/
  end

  test "does not warn when only the guide presentation changed" do
    prepare_future_alert
    @programme.update!(titles: [{ "value" => "MacGyver - Saison 1", "language" => "fr" }])
    intent = Tv::RecordingIntentSelector.new(broadcast_observation: @programme).call
    link_for(intent, name: "MacGyver")
    current = replace_guide

    get tv_guide_url, params: guide_params

    assert_response :success
    assert_select "[data-tv-guide-refresh-alert]", count: 0
    assert_select "[data-tv-guide-unplaced-alerts]", count: 0
    assert_select "[data-tv-guide-programme='#{current.id}'][data-tv-guide-recording-status='selected']"
  end

  test "does not warn for a hidden subtitle change on a documentary" do
    prepare_future_alert
    @programme.update!(subtitles: [{ "value" => "Documentaire", "language" => "fr" }])
    intent = Tv::RecordingIntentSelector.new(broadcast_observation: @programme).call
    link_for(intent)
    current = replace_guide
    current.update!(subtitles: [{ "value" => "Santé", "language" => "fr" }])

    get tv_guide_url, params: guide_params

    assert_response :success
    assert_select "[data-tv-guide-programme='#{current.id}'] [data-tv-guide-refresh-alert]", count: 0
  end

  test "shows both titles when the broadcast at the selected time changed" do
    prepare_future_alert
    intent = Tv::RecordingIntentSelector.new(broadcast_observation: @programme).call
    link_for(intent)
    current = replace_guide
    current.update!(titles: [{ "value" => "Autre film", "language" => "fr" }])

    get tv_guide_url, params: guide_params

    assert_response :success
    assert_select "[data-tv-guide-programme='#{current.id}'] .tv-guide-refresh-alert-detail",
                  text: /Ancien guide \(Kaffeine\) : Film du soir.*Nouveau guide : Autre film/m
    assert_select "[data-tv-guide-programme='#{current.id}'] .tv-guide-refresh-alert-detail ul li strong",
                  text: /Ancien guide \(Kaffeine\) : Film du soir/
    assert_select "[data-tv-guide-programme='#{current.id}'] .tv-guide-refresh-alert-detail ul li strong",
                  text: /Nouveau guide : Autre film/
  end

  test "offers the current guide title for a vidb managed Kaffeine schedule" do
    prepare_future_alert
    intent = Tv::RecordingIntentSelector.new(broadcast_observation: @programme).call
    link_for(intent)
    current = replace_guide
    current.update!(titles: [{ "value" => "Autre film", "language" => "fr" }])

    get tv_guide_url, params: guide_params

    assert_response :success
    assert_select "[data-tv-guide-programme='#{current.id}'] " \
                  "form[action='#{tv_recording_intent_schedule_title_path(intent)}']" do
      assert_select "input[name='broadcast_observation_id'][value='#{current.id}']"
      assert_select "button[data-tv-guide-rename]", text: /Utiliser ce titre/
    end

    intent.kaffeine_schedule_link.update!(name: "Autre film")
    get tv_guide_url, params: guide_params
    assert_select "[data-tv-guide-programme='#{current.id}'][data-tv-guide-recording-status='selected']"
    assert_select "[data-tv-guide-programme='#{current.id}'] [data-tv-guide-refresh-alert]", count: 0
  end

  test "leaves a new guide programme unselected without a Kaffeine link" do
    prepare_future_alert
    Tv::RecordingIntentSelector.new(broadcast_observation: @programme).call
    current = replace_guide
    current.update!(titles: [{ "value" => "Autre film", "language" => "fr" }])

    get tv_guide_url, params: guide_params

    assert_select "[data-tv-guide-programme='#{current.id}'][data-tv-guide-recording-status='unselected']"
    assert_select "[data-tv-guide-programme='#{current.id}'] [data-tv-guide-refresh-alert]", count: 0
  end

  test "shows a separate warning when the old time slot disappeared" do
    prepare_future_alert
    intent = Tv::RecordingIntentSelector.new(broadcast_observation: @programme).call
    link_for(intent)
    current = replace_guide(starts_at: @programme.starts_at + 2.hours)

    get tv_guide_url, params: guide_params

    assert_response :success
    assert_select "details[data-tv-guide-unplaced-alerts]:not([open])", text: /aucune plage aux mêmes horaires/ do
      assert_select "summary", text: /1 sélection à vérifier/
      assert_select "a[href='#{tv_kaffeine_schedules_path}']", text: /Consulter/
      assert_select "a[href='#{tv_recording_intents_path}']", text: /Gérer/
      assert_select "form", count: 0
    end
    assert_select "[data-tv-guide-unplaced-alerts] + section[data-tv-guide-day]", count: 1
    assert_select "[data-tv-guide-programme='#{current.id}'][data-tv-guide-recording-status='unselected']"
    assert_equal "selected", intent.reload.status
    assert_equal 123, intent.kaffeine_schedule_link.kaffeine_key
  end

  test "retains a verified recording after its Kaffeine link is no longer needed" do
    @programme.update!(episode_numbers: [{ 'system' => 'xmltv_ns', 'value' => '2.7.' }])
    previous = @programme.guide_channel.broadcast_observations.create!(
      fingerprint: 'f' * 64, starts_at: Time.utc(2026, 9, 25, 18), ends_at: Time.utc(2026, 9, 25, 19),
      titles: [{ 'value' => 'Film du soir - Saison 3', 'language' => 'fr' }],
      episode_numbers: @programme.episode_numbers
    )
    intent = Tv::RecordingIntentSelector.new(broadcast_observation: previous).call
    intent.update!(status: 'cancelled', recording_verified_at: Time.utc(2026, 9, 26, 12))
    get tv_guide_url, params: guide_params
    assert_select "#{programme_selector('unselected')} [data-tv-guide-previous-recording]", text: /Déjà enregistré/
    intent.update!(recording_verified_at: nil)
    get tv_guide_url, params: guide_params
    assert_select "#{programme_selector('unselected')} [data-tv-guide-previous-recording]", count: 0
  end

  test "flags an available copy without a project for replacement even when its capture is gone" do
    episode = acquired_catalogue_episode
    episode.video_assets.create!(status: 'present', last_known_path: '/videos/acquired-episode.mkv', byte_size: 100,
                                  technical_details: { 'video_encoder_export' => { 'source_path' => '/absent/source.m2t' } })
    assert_no_difference(['Record.count', 'VideoAsset.count', 'Tv::RecordingIntent.count']) do
      get tv_guide_url, params: guide_params
    end
    assert_select "#{programme_selector('unselected')} [data-tv-guide-acquisition-kind='reencode']",
                  text: /Réencodage souhaité/
    assert_select "#{programme_selector('unselected')}[data-tv-guide-acquisition-tone='recommended']"
    assert_select "#{programme_selector('unselected')} [data-tv-guide-acquired-episode-detail] a[href='#{record_path(episode)}']"
    assert_select "#{programme_selector('unselected')} form[action='#{tv_recording_intents_path}']"
    assert_equal 8, episode.reload.rank
    assert_equal 3, episode.parent.rank
    intent = Tv::RecordingIntentSelector.new(broadcast_observation: @programme).call
    link_for(intent)
    get tv_guide_url, params: guide_params
    assert_select "#{programme_selector('selected')}[data-tv-guide-acquisition-tone='recommended']"
    assert_select "#{programme_selector('selected')} [data-tv-guide-schedule]"
  end

  test "recognizes an associated video_encoder project and keeps rerun scheduling available" do
    episode = acquired_catalogue_episode
    Dir.mktmpdir do |directory|
      output = File.join(directory, 'episode.mkv')
      project = { 'format' => 'video_encoder.trim_project', 'version' => 2,
                  'sources' => [{ 'id' => 'source', 'path' => '/absent/source.m2t' }],
                  'timeline' => [{ 'type' => 'segment', 'source_id' => 'source', 'start_frame' => 0, 'end_frame' => 100 }] }
      File.write(File.join(directory, 'episode.json'), JSON.generate(project))
      episode.video_assets.create!(status: 'present', last_known_path: output, byte_size: 100)
      get tv_guide_url, params: guide_params
      assert_select "#{programme_selector('unselected')} [data-tv-guide-acquisition-kind='available']",
                    text: /Déjà encodé avec video_encoder/
      assert_select "#{programme_selector('unselected')}[data-tv-guide-acquisition-tone='unnecessary']"
      assert_select "#{programme_selector('unselected')} form[action='#{tv_recording_intents_path}']"

      episode.parent.parent.update!(tv_acquisition_advice_hidden: true)
      get tv_guide_url, params: guide_params
      assert_select "#{programme_selector('unselected')}[data-tv-guide-acquisition-tone='unnecessary']"
      assert_select "#{programme_selector('unselected')} > [data-tv-guide-acquisition-dot]", count: 1
    end
  end

  test "keeps a deleted copy as acquisition history without claiming it is available" do
    episode = acquired_catalogue_episode
    episode.video_assets.create!(status: 'deleted', last_known_path: '/videos/old-episode.m4v', byte_size: 100)
    get tv_guide_url, params: guide_params
    assert_select "#{programme_selector('unselected')} [data-tv-guide-acquisition-kind='history']",
                  text: /indisponible/
    assert_select "#{programme_selector('unselected')} [data-tv-guide-acquisition-kind='available']", count: 0
  end

  test "retains acquisition history after the last copy reference is removed" do
    episode = acquired_catalogue_episode
    copy = episode.video_assets.create!(status: 'deleted', last_known_path: '/videos/old-episode.m4v', byte_size: 100)
    copy.destroy!
    assert episode.reload.ever_acquired
    get tv_guide_url, params: guide_params
    assert_select "#{programme_selector('unselected')} [data-tv-guide-acquisition-kind='history']",
                  text: /indisponible/
  end

  test "an ancestor recording flag cannot mark an unacquired episode" do
    episode = acquired_catalogue_episode
    episode.parent.parent.update!(ever_acquired: true)
    get tv_guide_url, params: guide_params
    assert_select "#{programme_selector('unselected')} [data-tv-guide-acquired-episode]", count: 0
  end

  test "shows a quarantined source separately from a completed encoded episode" do
    @programme.update!(episode_numbers: [{ 'system' => 'xmltv_ns', 'value' => '2.7.' }],
                       subtitles: [{ 'value' => 'Épisode acquis', 'language' => 'fr' }])
    Dir.mktmpdir do |directory|
      File.write(File.join(directory, 'Film du soir - S03 E08 - Épisode acquis.m2t'), 'capture')
      index = Tv::CaptureEpisodeIndex.new(capture_roots: [], quarantine_roots: [directory],
                                         cache: ActiveSupport::Cache::MemoryStore.new)
      Tv::CaptureEpisodeIndex.stub(:new, -> { index }) do
        get tv_guide_url, params: guide_params
      end
      assert_select "#{programme_selector('unselected')} [data-tv-guide-acquisition-kind='quarantine']",
                    text: /Source en quarantaine/
      assert_select "#{programme_selector('unselected')}[data-tv-guide-acquisition-tone='unnecessary']"
      assert_select "#{programme_selector('unselected')} [data-tv-guide-acquired-episode-detail]", text: /ne garantit/
      assert_select "#{programme_selector('unselected')} form[action='#{tv_recording_intents_path}']"
    end
  end


  test "Harry Potter with a project inside a collection gets an orange acquisition dot" do
    title = "Harry Potter et le Prisonnier d'Azkaban"
    @programme.update!(titles: [{ 'value' => title, 'language' => 'fr' }], episode_numbers: [], subtitles: [])
    language = LanguageVersion.find_or_create_by!(short_name: 'IND') { |item| item.long_name = 'Indéterminée' }
    collection = Record.create!(french_title: 'Harry Potter', record_kind: 'collection', language_version: language)
    film = collection.children.create!(french_title: title, original_title: 'Harry Potter and the Prisoner of Azkaban',
                                       record_kind: 'standalone_video', language_version: language)
    without_local_capture_sources do
      Dir.mktmpdir do |directory|
        stem = File.join(directory, "03 - #{title} (Harry Potter and the Prisoner of Azkaban) ")
        project = { 'format' => 'video_encoder.trim_project', 'version' => 2,
                    'sources' => [{ 'id' => 'source', 'path' => '/absent/source.m2t' }],
                    'timeline' => [{ 'type' => 'segment', 'source_id' => 'source', 'start_frame' => 0, 'end_frame' => 100 }] }
        File.write("#{stem}.json", JSON.generate(project))
        film.video_assets.create!(status: 'present', last_known_path: "#{stem}.mkv", byte_size: 100)
        assert_no_difference(['Record.count', 'VideoAsset.count', 'Tv::RecordingIntent.count']) do
          get tv_guide_url, params: guide_params
        end
        assert_select "#{programme_selector('unselected')}[data-tv-guide-acquisition-tone='unnecessary']"
        assert_select "#{programme_selector('unselected')} > [data-tv-guide-acquisition-dot]", count: 1
        assert_select "#{programme_selector('unselected')} [data-tv-guide-acquired-episode-detail] a[href='#{record_path(film)}']"
        File.delete("#{stem}.json")
        get tv_guide_url, params: guide_params
        assert_select "#{programme_selector('unselected')}[data-tv-guide-acquisition-tone='recommended']"
      end
    end
  end


  test "an individual documentary with an undetermined kind and a project is acquired" do
    title = 'Documentaire français inédit'
    @programme.update!(titles: [{ 'value' => title, 'language' => 'fr' }], episode_numbers: [], subtitles: [])
    language = LanguageVersion.find_or_create_by!(short_name: 'IND') { |item| item.long_name = 'Indéterminée' }
    work = Record.create!(french_title: title, record_kind: 'undetermined', language_version: language)
    without_local_capture_sources do
      Dir.mktmpdir do |directory|
        stem = File.join(directory, title)
        project = { 'format' => 'video_encoder.trim_project', 'version' => 2,
                    'sources' => [{ 'id' => 'source', 'path' => '/absent/source.m2t' }],
                    'timeline' => [{ 'type' => 'segment', 'source_id' => 'source', 'start_frame' => 0, 'end_frame' => 100 }] }
        File.write("#{stem}.json", JSON.generate(project))
        work.video_assets.create!(status: 'present', last_known_path: "#{stem}.mkv", byte_size: 100)
        get tv_guide_url, params: guide_params
        assert_select "#{programme_selector('unselected')}[data-tv-guide-acquisition-tone='unnecessary']"
        assert_select "#{programme_selector('unselected')} [data-tv-guide-acquired-episode-detail] a[href='#{record_path(work)}']"
        File.delete("#{stem}.json")
        get tv_guide_url, params: guide_params
        assert_select "#{programme_selector('unselected')}[data-tv-guide-acquisition-tone='recommended']"
      end
    end
  end

  def acquired_catalogue_episode
    @programme.update!(episode_numbers: [{ 'system' => 'xmltv_ns', 'value' => '2.7.' }],
                       subtitles: [{ 'value' => 'Épisode acquis', 'language' => 'fr' }])
    language = LanguageVersion.find_or_create_by!(short_name: 'IND') { |item| item.long_name = 'Indéterminée' }
    root = Record.create!(french_title: 'Film du soir', record_kind: 'series', language_version: language)
    season = root.children.create!(french_title: 'Saison 03', record_kind: 'season', rank: 3, language_version: language)
    season.children.create!(french_title: 'Épisode acquis', record_kind: 'episode', rank: 8,
                            language_version: language, is_recorded: false, is_available: false)
  end

  private

  def without_local_capture_sources
    index = Tv::CaptureEpisodeIndex.new(capture_roots: [], quarantine_roots: [],
                                       cache: ActiveSupport::Cache::MemoryStore.new)
    Tv::CaptureEpisodeIndex.stub(:new, -> { index }) { yield }
  end

  def link_for(intent, name: "Film du soir")
    schedule = Tv::KaffeineSchedule.new(
      key: 123, name:, channel: "France 2",
      starts_at: intent.capture_starts_at,
      duration_seconds: (intent.capture_ends_at - intent.capture_starts_at).to_i,
      repeat: 0, non_inactive: false
    )
    Tv::KaffeineScheduleLink.attach!(recording_intent: intent, schedule:, origin: :created_by_vidb)
  end

  def prepare_future_alert
    @alert_date = "2030-09-27"
    @programme.update!(
      starts_at: Time.utc(2030, 9, 27, 18),
      ends_at: Time.utc(2030, 9, 27, 19, 30)
    )
  end

  def replace_guide(episode_numbers: @programme.episode_numbers, starts_at: @programme.starts_at)
    current = replacement_programme(episode_numbers, starts_at)
    replacement_import.guide_import_observations.create!(broadcast_observation: current)
    current
  end

  def replacement_import
    @source.guide_imports.create!(
      document_sha256: "d" * 64, document_byte_size: 100,
      status: "succeeded", started_at: Time.utc(2030, 9, 27),
      finished_at: Time.utc(2030, 9, 27, 0, 1)
    )
  end

  def replacement_programme(episode_numbers, starts_at)
    @programme.guide_channel.broadcast_observations.create!(
      fingerprint: "e" * 64, starts_at:, ends_at: starts_at + 90.minutes,
      titles: [{ "value" => @programme.titles.first.fetch("value").sub(/ - Saison \d+\z/, ""),
                 "language" => "fr" }],
      subtitles: @programme.subtitles, episode_numbers:
    )
  end

  def assert_selected_programme(intent)
    assert_select(selected_programme_selector, count: 1)

    assert_select programme_selector("selected") do
      assert_cancellation_form(intent)
      assert_information_button
      assert_select("form[action='#{tv_recording_intents_path}']", count: 0)
    end
  end

  def selected_programme_selector
    "#{programme_selector('selected')}" \
      ".tv-guide-programme--recording-selected"
  end

  def assert_cancellation_form(intent)
    assert_select(
      "form[action='#{tv_recording_intent_path(intent)}']" \
      "[method='post']"
    ) do
      assert_select "input[name='_method'][value='delete']"
      assert_select(
        "button[data-tv-guide-recording-toggle]",
        count: 1
      )
    end
  end

  def assert_information_button
    assert_select(
      "button[data-tv-guide-information][type='button']" \
      "[aria-expanded='false']",
      text: "i",
      count: 1
    )
  end

  def assert_scroll_restoration_hook
    assert_select(
      "[data-tv-guide-scroll]" \
      "[data-controller~='tv-guide-scroll']" \
      "[data-action*='submit->tv-guide-scroll#remember']",
      count: 1
    )
  end

  def programme_selector(status)
    "[data-tv-guide-programme='#{@programme.id}']" \
      "[data-tv-guide-recording-status='#{status}']"
  end

  def guide_params
    {
      date: @alert_date || "2026-09-27",
      guide_source_id: @source.id,
      zoom: "4",
      all_channels: "1"
    }
  end

  def create_source
    Tv::GuideSource.create!(
      name: "xml_tv_fr",
      display_name: "XML TV Fr"
    )
  end

  def create_guide_channel
    channel = Tv::Channel.create!(
      display_name: "France 2",
      logical_number: 2
    )

    @source.guide_channels.create!(
      external_id: "France2.fr",
      channel: channel
    )
  end

  def create_successful_import
    @source.guide_imports.create!(
      document_sha256: "a" * 64,
      document_byte_size: 100,
      status: "succeeded",
      started_at: Time.utc(2026, 9, 26, 8),
      finished_at: Time.utc(2026, 9, 26, 8, 1)
    )
  end

  def create_programme(guide_channel, guide_import)
    programme = guide_channel.broadcast_observations.create!(
      fingerprint: "b" * 64,
      starts_at: Time.utc(2026, 9, 27, 18),
      ends_at: Time.utc(2026, 9, 27, 19, 30),
      titles: [{ "value" => "Film du soir", "language" => "fr" }]
    )

    guide_import.guide_import_observations.create!(
      broadcast_observation: programme
    )

    programme
  end
end
