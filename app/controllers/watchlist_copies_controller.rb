# frozen_string_literal: true

class WatchlistCopiesController < ApplicationController
  VIDEO_EXTENSIONS = %w[.mkv .m4v .mp4 .avi .mov .mpg .mpeg .webm .vob .ts .m2t .wmv].freeze

  def show
    asset = VideoAsset.status_present.find(params[:id])
    path = video_path(asset.last_known_path)
    return head :not_found unless path

    send_file_headers!(filename: File.basename(path), type: 'application/octet-stream', disposition: 'attachment')
    response.headers['Content-Length'] = File.size(path).to_s
    self.response_body = file_chunks(path)
  end

  private

  def file_chunks(path)
    Enumerator.new do |chunks|
      File.open(path, 'rb') do |file|
        while (chunk = file.read(64 * 1024))
          chunks << chunk
        end
      end
    end
  end

  def video_path(path)
    root = File.realpath('/videos')
    resolved = File.realpath(path)
    return unless resolved.start_with?("#{root}/") && File.file?(resolved) &&
                  VIDEO_EXTENSIONS.include?(File.extname(resolved).downcase)

    resolved
  rescue SystemCallError
    nil
  end
end
