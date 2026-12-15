# frozen_string_literal: true

module WasteCarriersEngine
  class PadlockPaymentService < GovpayPaymentService
    def initiate
      user_id = DefraRuby::Padlock::UserDetailsService.run(email: @current_user.email).user_id

      govpay_payment = JSON.parse(govpay_payment_response.body)
      @order.update!(govpay_id: govpay_payment["payment_id"])

      body = DefraRuby::Padlock::BuildPaymentRequestBodyService.run(
        user_id: user_id,
        amount: @order.total_amount,
        payment_id: govpay_payment["payment_id"],
        one_time_token: govpay_payment.dig("_links", "auth_url_post", "params", "one_time_token"),
        transaction_reference: @order.order_code,
        description: payment_description
      )
      DefraRuby::Padlock::InitiatePaymentService.run(body: body)
    end

    private

    def payment_params
      {
        amount: @order.total_amount,
        reference: @order.order_code,
        description: payment_description,
        moto: true,
        authorisation_mode: "moto_api"
      }
    end

    def payment_description
      "Your Waste Carrier Registration #{@transient_registration.reg_identifier}"
    end
  end
end
