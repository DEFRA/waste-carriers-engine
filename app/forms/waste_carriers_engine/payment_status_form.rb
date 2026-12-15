# frozen_string_literal: true

module WasteCarriersEngine
  class PaymentStatusForm < ::WasteCarriersEngine::BaseForm
    def self.can_navigate_flexibly?
      false
    end
  end
end
