# frozen_string_literal: true

require 'test_helper'

class MontageProvenanceTest < ActiveSupport::TestCase
  test 'legacy receipts and sources without a scheduling match' do
    assert_empty VideoAssets::MontageProvenance.call({})
    sources = [{ 'name' => 'Archive.m4v' }, { 'name' => 'Capture.m2t' }]
    receipt = { 'montage_sources' => sources }
    assert_equal sources, VideoAssets::MontageProvenance.call(receipt).dig('video_encoder_provenance', 'sources')
  end
end
