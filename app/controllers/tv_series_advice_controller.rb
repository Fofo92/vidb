class TvSeriesAdviceController < ApplicationController
  def update
    series = Record.where(record_kind: 'series').find(params.require(:series_id))
    hidden = params.require(:hidden) == '1'
    series.update!(tv_acquisition_advice_hidden: hidden)
    notice = hidden ? 'Conseils masqués pour cette série.' : 'Conseils rétablis pour cette série.'
    redirect_to tv_guide_path(params.permit(:date, :guide_source_id, :zoom, :all_channels)), notice:
  end
end
