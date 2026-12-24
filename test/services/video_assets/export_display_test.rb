# frozen_string_literal: true

require 'test_helper'

class ExportDisplayTest < ActiveSupport::TestCase
  test 'uses the Paris export day even without montage provenance' do
    receipt = { 'format' => 'video_encoder.completed_export', 'completed_at' => '2026-07-01T22:30:00Z' }
    asset = VideoAsset.new(technical_details: { 'video_encoder_export' => receipt })
    assert_equal 'Encodé avec video_encoder le 02/07/2026', VideoAssets::ExportDisplay.label(asset)
    assert_equal '21/11/2026', VideoAssets::ExportDisplay.source_day('2026-11-21')
  end

  test 'distinguishes a missing date from a missing receipt' do
    asset = VideoAsset.new(technical_details: {})
    assert_nil VideoAssets::ExportDisplay.label(asset)
    asset.technical_details['video_encoder_export'] = { 'format' => 'video_encoder.completed_export' }
    assert_equal 'Encodé avec video_encoder', VideoAssets::ExportDisplay.label(asset)
  end
end
