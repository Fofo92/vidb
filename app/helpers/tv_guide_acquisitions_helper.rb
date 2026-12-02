module TvGuideAcquisitionsHelper
  ACQUISITION_ADVICE = {
    'recommended' => 'Nouvelle capture utile',
    'unnecessary' => 'Nouvelle capture non nécessaire',
    'review' => 'Acquisition à vérifier',
    'catalogue_seen' => 'Fiche vidb sans copie, visionnée',
    'catalogue_unseen' => 'Fiche vidb sans copie, non visionnée'
  }.freeze

  def tv_guide_acquisition_tone(acquired:, previous:)
    return previous ? 'review' : nil unless acquired
    return acquired.catalogue_status if acquired.catalogue_status
    return 'unnecessary' if %w[available capture quarantine].include?(acquired.kind)
    return 'recommended' if %w[reencode replace_copy].include?(acquired.kind)

    'review'
  end

  def tv_guide_acquisition_advice(tone)
    ACQUISITION_ADVICE.fetch(tone)
  end
end
