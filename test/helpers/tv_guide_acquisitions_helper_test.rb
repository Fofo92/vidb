require 'test_helper'

class TvGuideAcquisitionsHelperTest < ActiveSupport::TestCase
  include TvGuideAcquisitionsHelper

  def tone(kind = nil, previous: nil, catalogue_status: nil)
    acquired = Tv::EpisodeAcquisition.new(kind: kind, catalogue_status: catalogue_status) if kind
    tv_guide_acquisition_tone(acquired: acquired, previous: previous)
  end

  test 'green is reserved for an available old copy explicitly eligible for replacement' do
    assert_equal 'recommended', tone('reencode')
    assert_nil tone
    %w[history recorded].each { |kind| assert_equal 'review', tone(kind) }
  end

  test 'catalogue entries without copies distinguish seen and unseen works' do
    assert_equal 'catalogue_seen', tone('recorded', catalogue_status: 'catalogue_seen')
    assert_equal 'catalogue_unseen', tone('catalogue', catalogue_status: 'catalogue_unseen')
  end

  test 'orange covers encoded copies and existing sources including quarantine' do
    %w[available capture quarantine].each { |kind| assert_equal 'unnecessary', tone(kind) }
    assert_equal 'review', tone(previous: Object.new)
  end

  test 'uncertain project evidence stays neutral and all colors have textual advice' do
    assert_equal 'review', tone('project_review')
    assert_equal 'review', tone('unknown-future-kind')
    assert_equal 'Nouvelle capture utile', tv_guide_acquisition_advice('recommended')
    assert_equal 'Nouvelle capture non nécessaire', tv_guide_acquisition_advice('unnecessary')
    assert_equal 'Acquisition à vérifier', tv_guide_acquisition_advice('review')
  end
end
