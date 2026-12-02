module Tv
  EpisodeAcquisition = Struct.new(:kind, :label, :description, :record_id, :paths, :catalogue_status,
                                  keyword_init: true)
end
