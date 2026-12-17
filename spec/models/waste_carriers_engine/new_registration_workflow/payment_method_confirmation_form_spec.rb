# frozen_string_literal: true

require "rails_helper"

module WasteCarriersEngine
  RSpec.describe NewRegistration do
    subject { build(:new_registration, workflow_state: "payment_method_confirmation_form", temp_payment_method: "card") }

    describe "#workflow_state" do
      context "with :payment_method_confirmation_form state transitions" do
        context "with :next transition" do
          it_behaves_like "has next transition", next_state: "govpay_form"

          context "when padlock payments are enabled in the back office" do
            before do
              allow(WasteCarriersEngine.configuration).to receive(:host_is_back_office?).and_return(true)
              allow(FeatureToggle).to receive(:active?).and_call_original
              allow(FeatureToggle).to receive(:active?).with(:enable_padlock_payments).and_return(true)
            end

            it_behaves_like "has next transition", next_state: "payment_status_form"
          end
        end
      end
    end
  end
end
