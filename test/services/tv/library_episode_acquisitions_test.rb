require 'test_helper'

class Tv::LibraryEpisodeAcquisitionsTest < ActiveSupport::TestCase
  Asset = Struct.new(:status, :broadcast_part_number, :condition, :language_version) do
    def effective_condition
      condition || {}
    end

    def status_present?
      status == 'present'
    end
  end
  Episode = Struct.new(:id, :video_assets, :broadcast_part_count, :ever_acquired, :is_seen)

  def evidence(assets, parts: 1, acquired: false, project_state: :associated, seen: false)
    record = Episode.new(42, assets, parts, acquired, seen)
    candidates = Object.new
    candidates.define_singleton_method(:call) { |_| { 7 => record } }
    projects = Object.new
    projects.define_singleton_method(:call) { |_| project_state }
    Tv::LibraryEpisodeAcquisitions.new(candidates: candidates, projects: projects).call([])[7]
  end

  test 'a completed copy is acquired independently of capture history or source paths' do
    result = evidence([Asset.new('present', nil)])
    assert_equal 'available', result.kind
    assert_equal 42, result.record_id
  end

  test 'an incomplete or severely damaged copy alone calls for replacement' do
    [{ 'integrality' => 'incomplete' }, { 'damage' => 'severe' }].each do |condition|
      bad = Asset.new('present', nil, condition)
      good = Asset.new('present', nil, { 'integrality' => 'complete', 'damage' => 'none' })
      assert_equal 'replace_copy', evidence([bad], acquired: true).kind
      assert_equal 'available', evidence([bad, good], acquired: true).kind
    end
  end

  test 'a partial VMST still recommends recapture when the only alternative is VF' do
    version = Struct.new(:short_name)
    partial = Asset.new('present', nil, { 'integrality' => 'complete', 'vmst_partial' => true }, version.new('VMST'))
    french = Asset.new('present', nil, {}, version.new('VF'))
    full = Asset.new('present', nil, { 'integrality' => 'complete' }, version.new('VMST'))

    assert_equal 'replace_copy', evidence([partial, french]).kind
    assert_match 'VMST partielle', evidence([partial, french]).label
    assert_equal 'available', evidence([partial, french, full]).kind
  end

  test 'a damaged second part cannot complete an otherwise healthy multipart copy' do
    first = Asset.new('present', 1)
    second = Asset.new('present', 2, { 'damage' => 'severe' })
    assert_equal 'replace_copy', evidence([first, second], parts: 2).kind
  end

  test 'slight damage calls for review when no healthy coverage is available' do
    asset = Asset.new('present', nil, { 'damage' => 'light' })
    assert_equal 'copy_review', evidence([asset]).kind
  end

  test 'missing and deleted copies remain historical acquisitions rather than available copies' do
    %w[missing deleted].each do |status|
      result = evidence([Asset.new(status, nil)])
      assert_equal 'history', result.kind
      assert_match 'indisponible', result.label
    end
  end

  test 'duplicate encodings of one part do not count as a complete episode' do
    part = Asset.new('present', 1)
    assert_nil evidence([part, part.dup], parts: 2)
    assert_equal 'history', evidence([part, part.dup], parts: 2, acquired: true).kind
    complete = evidence([part, Asset.new('present', 2)], parts: 2)
    assert_equal 'available', complete.kind
    incomplete_now = evidence([part, Asset.new('missing', 2)], parts: 2)
    assert_equal 'history', incomplete_now.kind
  end

  test 'historical acquisitions survive removal of all asset references' do
    result = evidence([], acquired: true, seen: true)
    assert_equal 'history', result.kind
    assert_equal 'catalogue_seen', result.catalogue_status
    assert_equal 'history', evidence([], acquired: true).kind
  end

  test 'external viewing and unknown history do not establish acquisition' do
    [false, nil].each do |acquired|
      result = evidence([], acquired: acquired, seen: true)
      assert_equal 'catalogue', result.kind
      assert_equal 'catalogue_seen', result.catalogue_status
    end
    assert_equal 'catalogue_unseen', evidence([], acquired: false).catalogue_status
  end

  test 'available copies without projects are candidates for reencoding regardless of audio or subtitles' do
    result = evidence([Asset.new('present', nil)], project_state: :absent)
    assert_equal 'reencode', result.kind
    assert_match 'Réencodage souhaité', result.label
    assert_equal 'project_review', evidence([Asset.new('present', nil)], project_state: :unknown).kind
  end

  test 'all parts need project coverage before an episode is considered encoded with video_encoder' do
    first = Asset.new('present', 1)
    second = Asset.new('present', 2)
    record = Episode.new(42, [first, second], 2, true)
    candidates = Object.new
    candidates.define_singleton_method(:call) { |_| { 7 => record } }
    projects = Object.new
    projects.define_singleton_method(:call) { |asset| asset.broadcast_part_number == 1 ? :associated : :absent }
    detector = Tv::LibraryEpisodeAcquisitions.new(candidates: candidates, projects: projects)
    assert_equal 'reencode', detector.call([]).fetch(7).kind
    projects.define_singleton_method(:call) { |_| :associated }
    assert_equal 'available', detector.call([]).fetch(7).kind
  end

end
