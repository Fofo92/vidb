require "test_helper"

class RecordTest < ActiveSupport::TestCase
  setup do
    @language_version = LanguageVersion.create!(
      short_name: "VF",
      long_name: "Version française"
    )

    create_available_record("Vu disponible 1", seen: true)
    create_available_record("Vu disponible 2", seen: true)
    create_record("Vu supprimé", seen: true, available: false)

    create_available_record("Non vu disponible", seen: false)
    create_record("Non vu supprimé 1", seen: false, available: false)
    create_record("Non vu supprimé 2", seen: false, available: false)
  end

  test "counts records by viewing and availability status" do
    assert_equal 3, Record.number_of_seen_records
    assert_equal 3, Record.number_of_unseen_records

    assert_equal 2, Record.number_of_seen_and_available_records
    assert_equal 1, Record.number_of_seen_and_removed_records
    assert_equal 1, Record.number_of_unseen_and_available_records
    assert_equal 2, Record.number_of_unseen_and_removed_records
  end

  test "treats nil statuses as false" do
    create_record("Statuts inconnus", seen: nil, available: nil)

    assert_equal 4, Record.number_of_unseen_records
    assert_equal 3, Record.number_of_unseen_and_removed_records
  end

  test "displays its own year when it has no descendants" do
    record = create_record(
      "Film isolé",
      seen: false,
      available: true
    )
    record.update!(year: 1998)

    assert_equal 1998, record.display_range_of_years
  end

  test "displays one year when all descendants have the same year" do
    parent = create_record(
      "Série uniforme",
      seen: false,
      available: true
    )

    create_child(parent, "Épisode 1", year: 2001)
    create_child(parent, "Épisode 2", year: 2001)

    assert_equal "2001", parent.display_range_of_years
  end

  test "displays the descendant year range" do
    parent = create_record(
      "Série étendue",
      seen: false,
      available: true
    )

    create_child(parent, "Premier épisode", year: 2001)
    create_child(parent, "Dernier épisode", year: 2003)

    assert_equal "2001-2003", parent.display_range_of_years
  end

  test "preserves the ancestry chain across three levels" do
    series = create_record(
      "Série",
      seen: false,
      available: true
    )
    season = create_child(series, "Saison 1")
    episode = create_child(season, "Épisode 1")

    assert_equal series, season.parent
    assert_equal season, episode.parent
    assert_equal [series, season], episode.ancestors
    assert_equal(
      "Série / Saison 1 / Épisode 1",
      episode.complete_title_with_parents
    )
  end

  test "uses every descendant to display the year range" do
    series = create_record(
      "Série",
      seen: false,
      available: true
    )
    season = create_child(series, "Saison 1")

    create_child(season, "Premier épisode", year: 2001)
    create_child(season, "Dernier épisode", year: 2003)

    assert_equal "2001-2003", series.display_range_of_years
  end

  test "adds every descendant length to the total" do
    series = create_record(
      "Série",
      seen: false,
      available: true
    )
    season = create_child(series, "Saison 1")

    create_child(season, "Épisode 1", length_in_mn: 45)
    create_child(season, "Épisode 2", length_in_mn: 50)

    assert_equal "01h35", series.formatted_total_length
  end

  test "destroys all descendants when destroying a parent" do
    series = create_record(
      "Série",
      seen: false,
      available: true
    )
    season = create_child(series, "Saison 1")
    episode = create_child(season, "Épisode 1")
    record_ids = [series.id, season.id, episode.id]

    assert_difference("Record.count", -3) do
      series.destroy!
    end

    assert_empty Record.where(id: record_ids)
  end

  test "counts episode states for a season" do
    series = create_record(
      "Série",
      seen: false,
      available: false
    )
    season = create_child(series, "Saison 1")

    episode_one = create_child(season, "Épisode 1")
    episode_one.update!(ever_acquired: true, is_seen: true)

    episode_two = create_child(season, "Épisode 2")
    episode_two.video_assets.create!(last_known_path: "/videos/episode-two.mkv")

    create_child(season, "Épisode 3")

    assert_equal 2, season.number_of_recorded_children
    assert_equal 1, season.number_of_seen_children
    assert_equal 1, season.number_of_available_children
  end

  test "requires at least one title" do
    record = build_record(french_title: nil)

    assert_not record.valid?
    assert record.errors[:french_title].any?
    assert record.errors[:original_title].any?

    record.original_title = "Original title"

    assert record.valid?

    record.french_title = "Titre français"
    record.original_title = nil

    assert record.valid?
  end

  test "requires a language version" do
    record = build_record(language_version: nil)

    assert_not record.valid?
    assert record.errors[:language_version].any?
  end

  test "accepts years from 1900 through the current year" do
    [1900, Date.current.year].each do |year|
      assert build_record(year: year).valid?
    end

    [1899, Date.current.year + 1].each do |year|
      assert_not build_record(year: year).valid?
    end
  end

  test "accepts only lengths between 10 and 240 minutes" do
    [nil, 10, 240].each do |length_in_mn|
      assert build_record(length_in_mn: length_in_mn).valid?
    end

    [9, 241].each do |length_in_mn|
      assert_not build_record(length_in_mn: length_in_mn).valid?
    end
  end

  test "accepts animation episodes from three minutes using their series genre" do
    series = build_record(record_kind: "series")
    series.genders << Gender.create!(name: "Animation")
    series.save!
    season = series.children.create!(french_title: "Saison 01", record_kind: "season",
                                     language_version: @language_version)
    episode = season.children.build(french_title: "Épisode court", record_kind: "episode",
                                    language_version: @language_version, length_in_mn: 3)
    assert_equal 3, episode.minimum_catalogue_length
    assert episode.valid?
    episode.save!
    episode.update!(length_in_mn: 7)
    assert_equal 7, episode.reload.length_in_mn
    episode.length_in_mn = 2
    assert_not episode.valid?
    assert episode.errors[:length_in_mn].any?
    episode.length_in_mn = 241
    assert_not episode.valid?
  end

  test "a direct animation genre also permits a three minute episode" do
    series = build_record(record_kind: "series")
    series.save!
    episode = series.children.build(french_title: "Court épisode", record_kind: "episode",
                                     language_version: @language_version, length_in_mn: 3)
    episode.genders << Gender.create!(name: "Animation")
    assert episode.valid?
  end

  test "the short animation limit does not apply to other episodes or standalone films" do
    animation = Gender.create!(name: "Animation")
    series = build_record(record_kind: "series")
    series.save!
    episode = series.children.build(french_title: "Taupek", record_kind: "episode",
                                     language_version: @language_version, length_in_mn: 3)
    assert_equal 10, episode.minimum_catalogue_length
    assert_not episode.valid?
    film = build_record(record_kind: "standalone_video", length_in_mn: 3)
    film.genders << animation
    assert_equal 10, film.minimum_catalogue_length
    assert_not film.valid?
  end

  test "allows a parent to contain both branches and leaves" do
    series = create_record(
      "Shaun le mouton",
      seen: false,
      available: false
    )

    season = create_child(
      series,
      "Saison 1",
      rank: 1
    )
    episode = create_child(
      season,
      "Épisode 1",
      rank: 1
    )
    film = create_child(
      series,
      "Shaun le mouton, le film",
      rank: 8
    )

    assert_equal [season, film], series.children.order(:rank).to_a
    assert_equal [series, season], episode.ancestors
    assert_equal [series], film.ancestors

    assert season.has_children?
    assert_not film.has_children?
  end

  test "defaults its kind to undetermined" do
    record = build_record

    assert_equal "undetermined", record.record_kind
    assert record.record_kind_undetermined?
  end

  test "accepts the supported record kinds" do
    supported_kinds = %w[
      undetermined
      standalone_video
      series
      season
      episode
    ]

    series = build_record(record_kind: "series")
    series.save!

    supported_kinds.each do |record_kind|
      record = build_record(record_kind: record_kind)
      record.parent = series if %w[season episode].include?(record_kind)
      assert record.valid?
      assert record.public_send("record_kind_#{record_kind}?")
      record.save!

      assert_equal record_kind, record.reload.record_kind
    end
  end

  test "rejects unsupported record kinds" do
    [nil, "", "unsupported_collection", "unknown"].each do |record_kind|
      record = build_record(record_kind: record_kind)

      assert_not record.valid?
      assert record.errors[:record_kind].any?
    end
  end

  test "database rejects unsupported record kinds" do
    record = create_record(
      "Fiche protégée",
      seen: false,
      available: false
    )

    assert_raises(ActiveRecord::StatementInvalid) do
      Record.transaction(requires_new: true) do
        record.update_column(:record_kind, "unsupported_collection")
      end
    end

    assert_equal "undetermined", record.reload.record_kind
  end

  test "changing its kind preserves hierarchy rank and states" do
    parent = create_record(
      "Série",
      seen: false,
      available: false
    )
    child = create_child(
      parent,
      "Épisode",
      rank: 7
    )
    child.update!(
      is_recorded: true,
      is_seen: true,
      is_available: false,
      is_checked: true
    )

    preserved_attributes = child.attributes.slice(
      "ancestry",
      "rank",
      "is_recorded",
      "is_seen",
      "is_available",
      "is_checked"
    )

    child.update!(record_kind: "episode")

    assert_equal(
      preserved_attributes,
      child.reload.attributes.slice(*preserved_attributes.keys)
    )
    assert_equal parent, child.parent
  end

  test "diagnoses the placement of root records" do
    expected_statuses = {
      "undetermined" => :undetermined,
      "standalone_video" => :consistent,
      "series" => :consistent,
      "season" => :inconsistent,
      "episode" => :inconsistent
    }

    expected_statuses.each do |kind, expected_status|
      record = build_record(record_kind: kind)

      assert_equal(
        expected_status,
        record.hierarchy_placement_status,
        "Unexpected placement status for root #{kind}"
      )
    end
  end

  test "diagnoses placement from the immediate parent kind" do
    kinds = %w[undetermined standalone_video series season episode]
    expected_statuses = {
      "undetermined" => [
        :undetermined, :undetermined, :inconsistent,
        :undetermined, :undetermined
      ],
      "standalone_video" => [
        :inconsistent, :inconsistent, :inconsistent,
        :inconsistent, :inconsistent
      ],
      "series" => [
        :undetermined, :inconsistent, :inconsistent,
        :consistent, :consistent
      ],
      "season" => [
        :undetermined, :inconsistent, :inconsistent,
        :inconsistent, :consistent
      ],
      "episode" => [
        :inconsistent, :inconsistent, :inconsistent,
        :inconsistent, :inconsistent
      ]
    }

    expected_statuses.each do |parent_kind, statuses|
      parent = build_record
      parent.save!

      # Represent historical placements, including inconsistent roots.
      parent.update!(record_kind: parent_kind)

      kinds.zip(statuses).each do |child_kind, expected_status|
        child = build_record(
          record_kind: child_kind,
          parent: parent
        )

        assert_equal(
          expected_status,
          child.hierarchy_placement_status,
          "Unexpected placement status for #{parent_kind} -> #{child_kind}"
        )
      end
    end
  end

  test "rejects a new record with an inconsistent hierarchy placement" do
    record = build_record(record_kind: "season")

    assert_not record.save
    assert record.errors[:parent_id].any?
  end

  test "rejects a new child under an incompatible parent" do
    parent = build_record(record_kind: "standalone_video")
    parent.save!

    child = build_record(
      record_kind: "episode",
      parent: parent
    )

    assert_not child.save
    assert child.errors[:parent_id].any?
  end

  test "accepts a new child with a consistent hierarchy placement" do
    series = build_record(record_kind: "series")
    series.save!

    season = build_record(
      record_kind: "season",
      parent: series
    )

    assert season.save
    assert_equal :consistent, season.hierarchy_placement_status
  end

  test "accepts a new child with an undetermined hierarchy placement" do
    parent = build_record(record_kind: "undetermined")
    parent.save!

    episode = build_record(
      record_kind: "episode",
      parent: parent
    )

    assert episode.save
    assert_equal :undetermined, episode.hierarchy_placement_status
  end

  test "rejects moving a record under an incompatible parent" do
    series = build_record(record_kind: "series")
    series.save!

    episode = build_record(
      record_kind: "episode",
      parent: series
    )
    episode.save!

    standalone_video = build_record(
      record_kind: "standalone_video"
    )
    standalone_video.save!

    episode.parent = standalone_video

    assert_not episode.save
    assert episode.errors[:parent_id].any?
    assert_equal series, episode.reload.parent
  end

  test "allows ordinary changes to an existing inconsistent record" do
    record = build_record
    record.save!
    record.update_column(:record_kind, "season")

    assert_equal :inconsistent, record.reload.hierarchy_placement_status

    assert record.update(french_title: "Saison historique")
    assert_equal "Saison historique", record.reload.french_title
  end

  test "allows changing kind when it reveals an existing inconsistency" do
    record = build_record
    record.save!

    assert record.update(record_kind: "episode")
    assert_equal :inconsistent, record.reload.hierarchy_placement_status
  end

  test "allows correcting an existing inconsistent placement" do
    episode = build_record
    episode.save!
    episode.update_column(:record_kind, "episode")

    assert_equal :inconsistent, episode.reload.hierarchy_placement_status

    series = build_record(record_kind: "series")
    series.save!

    episode.parent = series

    assert episode.save
    assert_equal :consistent, episode.reload.hierarchy_placement_status
    assert_equal series, episode.parent
  end

  test "checks the final kind when parent and kind change together" do
    series = build_record(record_kind: "series")
    series.save!

    child = build_record(
      record_kind: "undetermined",
      parent: series
    )
    child.save!

    standalone_video = build_record(
      record_kind: "standalone_video"
    )
    standalone_video.save!

    child.assign_attributes(
      parent: standalone_video,
      record_kind: "episode"
    )

    assert_not child.save
    assert child.errors[:parent_id].any?

    child.reload

    assert_equal series, child.parent
    assert child.record_kind_undetermined?
  end

  test "rejects detaching an episode to the root" do
    series = build_record(record_kind: "series")
    series.save!

    episode = build_record(
      record_kind: "episode",
      parent: series
    )
    episode.save!

    episode.parent = nil

    assert_not episode.save
    assert episode.errors[:parent_id].any?
    assert_equal series, episode.reload.parent
  end

  test "allows detaching a historical standalone video to the root" do
    series = build_record(record_kind: "series")
    series.save!

    record = build_record(
      record_kind: "undetermined",
      parent: series
    )
    record.save!

    record.update!(record_kind: "standalone_video")

    assert_equal :inconsistent, record.hierarchy_placement_status

    record.parent = nil

    assert record.save
    assert record.root?
    assert_equal :consistent, record.hierarchy_placement_status
  end

  test "lists the kinds allowed for new hierarchy placements" do
    assert_equal(
      %w[undetermined standalone_video collection series],
      Record.allowed_record_kinds_for_new_hierarchy
    )

    parent = build_record
    parent.save!

    expected_kinds_by_parent_kind = {
      "undetermined" => %w[
        undetermined
        standalone_video
        season
        episode
      ],
      "series" => %w[
        undetermined
        season
        episode
      ],
      "season" => %w[
        undetermined
        episode
      ]
    }

    expected_kinds_by_parent_kind.each do |parent_kind, expected_kinds|
      parent.update!(record_kind: parent_kind)

      assert_equal(
        expected_kinds,
        Record.allowed_record_kinds_for_new_hierarchy(
          parent: parent
        ),
        "Unexpected kinds for a child of #{parent_kind}"
      )
    end
  end

  test "reports whether a record may receive hierarchy children" do
    expected_results = {
      "undetermined" => true,
      "series" => true,
      "season" => true,
      "standalone_video" => false,
      "episode" => false
    }

    record = build_record
    record.save!

    expected_results.each do |record_kind, expected_result|
      record.update!(record_kind: record_kind)

      assert_equal(
        expected_result,
        record.allows_new_hierarchy_children?,
        "Unexpected child capability for #{record_kind}"
      )
    end
  end

  test "moves an episode without changing any rank" do
    series = build_record(record_kind: "series")
    series.save!

    source_season = build_record(
      record_kind: "season",
      parent: series,
      rank: 1
    )
    source_season.save!

    destination_season = build_record(
      record_kind: "season",
      parent: series,
      rank: 2
    )
    destination_season.save!

    source_sibling = build_record(
      record_kind: "episode",
      parent: source_season,
      rank: 2
    )
    source_sibling.save!

    moved_episode = build_record(
      record_kind: "episode",
      parent: source_season,
      rank: 3
    )
    moved_episode.save!

    destination_sibling = build_record(
      record_kind: "episode",
      parent: destination_season,
      rank: 3
    )
    destination_sibling.save!

    moved_episode.parent = destination_season

    assert moved_episode.save
    assert_equal destination_season, moved_episode.reload.parent
    assert_equal 3, moved_episode.rank
    assert_equal 2, source_sibling.reload.rank
    assert_equal 3, destination_sibling.reload.rank
  end

  test "moves a season branch without changing descendant ranks" do
    source_series = build_record(record_kind: "series")
    source_series.save!

    destination_series = build_record(record_kind: "series")
    destination_series.save!

    season = build_record(
      record_kind: "season",
      parent: source_series,
      rank: 4
    )
    season.save!

    first_episode = build_record(
      record_kind: "episode",
      parent: season,
      rank: 1
    )
    first_episode.save!

    special_episode = build_record(
      record_kind: "episode",
      parent: season,
      rank: 0
    )
    special_episode.save!

    original_episode_ancestries = {
      first_episode.id => first_episode.ancestry,
      special_episode.id => special_episode.ancestry
    }

    season.parent = destination_series

    assert season.save

    assert_equal destination_series, season.reload.parent
    assert_equal 4, season.rank

    assert_equal season, first_episode.reload.parent
    assert_equal 1, first_episode.rank

    assert_equal season, special_episode.reload.parent
    assert_equal 0, special_episode.rank

    assert_equal destination_series, first_episode.root
    assert_equal destination_series, special_episode.root

    assert_not_equal(
      original_episode_ancestries.fetch(first_episode.id),
      first_episode.ancestry
    )
    assert_not_equal(
      original_episode_ancestries.fetch(special_episode.id),
      special_episode.ancestry
    )
  end

  test "rejects moving a record under itself" do
    series = build_record(record_kind: "series")
    series.save!

    series.parent = series

    assert_not series.save
    assert series.errors[:base].any?

    series.reload

    assert series.root?
  end

  test "rejects moving a record under one of its descendants" do
    series = build_record(record_kind: "series")
    series.save!

    season = build_record(
      record_kind: "season",
      parent: series,
      rank: 1
    )
    season.save!

    episode = build_record(
      record_kind: "episode",
      parent: season,
      rank: 1
    )
    episode.save!

    original_ancestries = {
      series.id => series.ancestry,
      season.id => season.ancestry,
      episode.id => episode.ancestry
    }

    series.parent = episode

    assert_not series.save
    assert series.errors[:base].any?

    assert_equal(
      original_ancestries.fetch(series.id),
      series.reload.ancestry
    )
    assert_equal(
      original_ancestries.fetch(season.id),
      season.reload.ancestry
    )
    assert_equal(
      original_ancestries.fetch(episode.id),
      episode.reload.ancestry
    )

    assert series.root?
    assert_equal series, season.parent
    assert_equal season, episode.parent
  end

  test "reports whether a record may be moved to the root" do
    expected_results = {
      "undetermined" => true,
      "standalone_video" => true,
      "series" => true,
      "season" => false,
      "episode" => false
    }

    record = build_record
    record.save!

    expected_results.each do |record_kind, expected_result|
      record.update!(record_kind: record_kind)

      assert_equal(
        expected_result,
        record.allows_root_hierarchy_placement?,
        "Unexpected root capability for #{record_kind}"
      )
    end
  end

  test "lists kinds allowed for bulk child qualification" do
    expected_kinds_by_parent_kind = {
      "undetermined" => %w[standalone_video season episode],
      "series" => %w[season episode],
      "season" => %w[episode],
      "standalone_video" => [],
      "episode" => []
    }

    parent = build_record
    parent.save!

    expected_kinds_by_parent_kind.each do |parent_kind, expected_kinds|
      parent.update!(record_kind: parent_kind)

      assert_equal(
        expected_kinds,
        parent.allowed_record_kinds_for_child_qualification,
        "Unexpected qualification choices for #{parent_kind}"
      )
    end
  end

  private

  def build_record(attributes = {})
    Record.new(
      {
        french_title: "Titre",
        language_version: @language_version
      }.merge(attributes)
    )
  end

  def create_available_record(title, seen:)
    record = create_record(title, seen: seen, available: false)
    record.video_assets.create!(last_known_path: "/videos/record-#{record.id}.mkv")
  end

  def create_record(title, seen:, available:)
    Record.create!(
      french_title: title,
      language_version: @language_version,
      is_seen: seen,
      is_available: available
    )
  end

  def create_child(parent, title, year: nil, length_in_mn: nil, rank: nil)
    parent.children.create!(
      french_title: title,
      year: year,
      length_in_mn: length_in_mn,
      rank: rank,
      language_version: @language_version
    )
  end
end
