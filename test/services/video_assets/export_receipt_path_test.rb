# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'

class VideoAssets::ExportReceiptPathTest < ActiveSupport::TestCase
  Paths = VideoAssets::ExportReceiptPath

  test 'the same receipt can be read in either location without accepting duplicates' do
    Dir.mktmpdir do |dir|
      video = File.join(dir, "L'école.mkv")
      visible = Paths.adjacent(video)
      hidden = Paths.hidden(video)
      File.write(visible, '{}')
      assert_equal visible, Paths.resolve(video)
      Dir.mkdir(File.dirname(hidden))
      File.rename(visible, hidden)
      assert_equal hidden, Paths.resolve(video)
      File.write(visible, '{}')
      assert_raises(ArgumentError) { Paths.resolve(video) }
    end
  end

  test 'a symbolic receipt directory cannot redirect reads' do
    Dir.mktmpdir do |dir|
      File.symlink(dir, File.join(dir, '.video_encoder'))
      assert_raises(ArgumentError) { Paths.resolve(File.join(dir, 'film.mkv')) }
    end
  end

  test 'archived receipts must have a unique original location' do
    video = '/videos/film.mkv'
    manifest = { Paths.hidden(video) => 'archived' }
    assert_equal 'archived', Paths.archived(manifest, video)
    manifest[Paths.adjacent(video)] = 'other'
    assert_nil Paths.archived(manifest, video)
  end
end
