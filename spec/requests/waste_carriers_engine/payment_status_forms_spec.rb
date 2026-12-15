# frozen_string_literal: true

require "webmock/rspec"
require "rails_helper"

module WasteCarriersEngine
  RSpec.describe "PaymentStatusForms" do
    let(:transient_registration) do
      create(:new_registration, :has_required_data, workflow_state: "payment_status_form", temp_payment_method: "card")
    end
    let(:order) { transient_registration.finance_details.orders.first }
    let(:details_service) { instance_double(GovpayPaymentDetailsService, govpay_payment_status: govpay_status) }
    let(:callback_service) { instance_double(GovpayCallbackService, process_payment: true) }

    before do
      transient_registration.prepare_for_payment(:govpay)
      order.update!(govpay_id: "govpay123")

      allow(GovpayPaymentDetailsService).to receive(:new).and_return(details_service)
      allow(GovpayCallbackService).to receive(:new).and_return(callback_service)
    end

    describe "GET new_payment_status_form_path" do
      let(:govpay_status) { "created" }

      it "shows the payment status page" do
        get new_payment_status_form_path(transient_registration.token)

        expect(response).to have_http_status(:ok)
      end
    end

    describe "POST check_payment_status_forms_path" do
      before { post check_payment_status_forms_path(token: transient_registration.token, uuid: order.payment_uuid) }

      context "when the payment has succeeded" do
        let(:govpay_status) { "success" }

        it "completes the registration" do
          expect(response).to redirect_to(new_registration_completed_form_path(transient_registration.token))
        end
      end

      context "when the payment is still in progress" do
        let(:govpay_status) { "created" }

        it "stays on the payment status page" do
          expect(response).to redirect_to(new_payment_status_form_path(transient_registration.token))
        end
      end

      context "when the payment has failed" do
        let(:govpay_status) { "failed" }

        it "returns to the payment summary" do
          expect(response).to redirect_to(new_payment_summary_form_path(transient_registration.token))
        end
      end
    end

    describe "POST cancel_payment_status_forms_path" do
      let(:govpay_status) { "created" }

      before do
        stub_request(:post, %r{/payments/govpay123/cancel}).to_return(status: 204)
        post cancel_payment_status_forms_path(token: transient_registration.token, uuid: order.payment_uuid)
      end

      it "cancels the payment in GovPay" do
        expect(a_request(:post, %r{/payments/govpay123/cancel})).to have_been_made
      end

      it "returns to the payment summary" do
        expect(response).to redirect_to(new_payment_summary_form_path(transient_registration.token))
      end
    end
  end
end
