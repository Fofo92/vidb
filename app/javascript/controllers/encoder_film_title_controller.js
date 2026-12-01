import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["duplicate"]
  static values = { version: String }

  connect() {
    this.update()
  }

  update() {
    if (!this.hasDuplicateTarget) return

    const selection = this.element.querySelector('select[name="film_language_version_id"]')
    const version = selection?.value ? selection.selectedOptions[0]?.textContent.trim() : this.versionValue
    this.duplicateTarget.hidden = version === "VF"
  }
}
