class TvRecordingIntentReconciliationsController < ApplicationController
  MAX_SELECTION = 50
  ERRORS = [*TvRecordingIntentCorrectionsController::ERRORS, ActiveRecord::RecordNotFound].freeze

  def create
    @errors = []
    @preview = []
    @applied = []
    if params[:batch_confirmation].present?
      apply_batch
    else
      prepare_batch
    end
    render :show
  end

  private

  def prepare_batch
    ids = params.permit(intent_ids: []).fetch(:intent_ids, []).uniq
    return @errors << 'Coche au moins une programmation.' if ids.empty?
    return @errors << "Sélectionne au plus #{MAX_SELECTION} programmations." if ids.size > MAX_SELECTION

    @preview = ids.filter_map { |id| preview_row(id) }
    return if @preview.empty?

    rows = @preview.map { |row| row.values_at(:id, :confirmation) }
    @batch_confirmation = verifier.generate([current_user.id, rows], expires_in: 15.minutes)
  end

  def preview_row(id)
    intent = Tv::RecordingIntent.find(id)
    current, desired, confirmation = correction(intent).preview('kaffeine', {})
    { id: intent.id, vidb: current[:vidb], kaffeine: desired, key: current.fetch(:live).key, confirmation: }
  rescue *ERRORS => e
    record_error(id, e)
    nil
  end

  def apply_batch
    user_id, rows = verifier.verified(params[:batch_confirmation])
    return @errors << 'Aperçu expiré. Prévisualise à nouveau la sélection.' unless user_id == current_user.id

    rows.each { |id, confirmation| apply_row(id, confirmation) }
  end

  def apply_row(id, confirmation)
    intent = Tv::RecordingIntent.find(id)
    correction(intent).apply(confirmation, expected_mode: 'kaffeine')
    @applied << id
  rescue *ERRORS => e
    record_error(id, e)
  end

  def correction(intent)
    Tv::RecordingScheduleCorrection.new(intent:)
  end

  def record_error(id, error)
    Rails.logger.warn("TV reconciliation rejected for intent #{id}: #{error.class}: #{error.message}")
    message = case error
              when Tv::RecordingScheduleCorrection::Conflict, Tv::MultiplexCapacityGuard::Warning
                error.message
              when ActiveRecord::RecordNotFound
                'Sélection introuvable.'
              else
                'Programmation à vérifier dans Kaffeine.'
              end
    @errors << "Sélection vidb n° #{id} · #{message}"
  end

  def verifier
    Rails.application.message_verifier(:tv_recording_intent_reconciliation)
  end
end
