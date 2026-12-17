# frozen_string_literal: true

require "webmock/rspec"
require "rails_helper"

module WasteCarriersEngine
  RSpec.describe PadlockPaymentService do
    let(:govpay_payments_url) { %r{/payments$} }
    let(:transient_registration) { create(:new_registration, :has_required_data) }
    let(:order) { transient_registration.finance_details.orders.first }
    let(:padlock_body) { { userId: 123_456 } }
    let(:govpay_response) do
      {
        payment_id: "govpay123",
        _links: { auth_url_post: { params: { one_time_token: "one-time-token" } } }
      }.to_json
    end

    before do
      allow(WasteCarriersEngine.configuration).to receive(:host_is_back_office?).and_return(true)
      transient_registration.prepare_for_payment(:govpay)

      stub_request(:post, govpay_payments_url).to_return(status: 201, body: govpay_response)

      allow(DefraRuby::Padlock::UserDetailsService).to receive(:run)
        .with(email: "agent@example.com").and_return(instance_double(DefraRuby::Padlock::UserResponse, user_id: 123_456))
      allow(DefraRuby::Padlock::BuildPaymentRequestBodyService).to receive(:run).and_return(padlock_body)
      allow(DefraRuby::Padlock::InitiatePaymentService).to receive(:run).and_return(true)
    end

    describe "#initiate" do
      let(:current_user) { Struct.new(:email).new("agent@example.com") }

      before { described_class.new(transient_registration, order, current_user).initiate }

      it "creates a moto_api payment in GovPay" do
        expect(a_request(:post, govpay_payments_url)
          .with(body: hash_including("moto" => true, "authorisation_mode" => "moto_api"))).to have_been_made
      end

      it "stores the GovPay payment id on the order" do
        expect(order.reload.govpay_id).to eq("govpay123")
      end

      it "sends the payment to Padlock" do
        expect(DefraRuby::Padlock::BuildPaymentRequestBodyService).to have_received(:run).with(
          user_id: 123_456,
          amount: order.total_amount,
          payment_id: "govpay123",
          one_time_token: "one-time-token",
          transaction_reference: order.order_code,
          description: "Your Waste Carrier Registration #{transient_registration.reg_identifier}"
        )
        expect(DefraRuby::Padlock::InitiatePaymentService).to have_received(:run).with(body: padlock_body)
      end
    end
  end
end
