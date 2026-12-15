module TvReducedPaddingConfirmation
  private

  def redirect_to_padding_proposal(path, error, return_to:)
    proposal = error.proposal
    token = padding_verifier.generate(proposal, purpose: :tv_reduced_padding, expires_in: 15.minutes)
    redirect_to path, flash: {
      tv_reduced_padding: proposal.merge("token" => token, "return_to" => return_to),
      alert: "Programmation suspendue : #{error.message}"
    }
  end

  def confirmed_padding(intent)
    return if params[:padding_confirmation].blank?

    proposal = padding_verifier.verified(params[:padding_confirmation], purpose: :tv_reduced_padding)
    unless proposal && proposal.fetch("intent_id") == intent.id && intent.status_selected?
      raise Tv::MultiplexCapacityGuard::Warning, "La proposition de marges a expiré ou la sélection a changé."
    end

    return proposal if proposal["adjustment"]

    proposal.values_at("before", "after")
  end

  def padding_verifier
    Rails.application.message_verifier(:tv_reduced_padding)
  end
end
