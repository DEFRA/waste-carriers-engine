# frozen_string_literal: true

module WasteCarriersEngine
  class PaymentStatusFormsController < ::WasteCarriersEngine::FormsController
    include UnsubmittableForm

    def new
      return unless super(PaymentStatusForm, "payment_status_form")

      order
    end

    def check
      return unless set_up_form(form_class: PaymentStatusForm, form: "payment_status_form", token: params[:token])

      @transient_registration.with_lock do
        case GovpayPaymentDetailsService.payment_status(govpay_payment_status)
        when :success
          respond_to_successful_payment
        when :pending
          respond_to_pending_payment
        else
          respond_to_unsuccessful_payment
        end
      end
    end

    def cancel
      return unless set_up_form(form_class: PaymentStatusForm, form: "payment_status_form", token: params[:token])

      DefraRubyGovpay::API.new(host_is_back_office: true).send_request(
        method: :post,
        path: "/payments/#{order.govpay_id}/cancel",
        is_moto: true
      )

      form_error_message(:cancel)
      return_to_payment_summary
    end

    private

    def order
      orders = @transient_registration.finance_details.orders
      @order ||= params[:uuid] ? orders.find_by(payment_uuid: params[:uuid]) : orders.first
    end

    def govpay_payment_status
      @govpay_payment_status ||= GovpayPaymentDetailsService.new(payment_uuid: order.payment_uuid, is_moto: true)
                                                            .govpay_payment_status
    end

    def respond_to_successful_payment
      GovpayCallbackService.new(order.payment_uuid, govpay_payment_status).process_payment
      @transient_registration.next!
      redirect_to_correct_form
    end

    def respond_to_pending_payment
      flash[:error] = I18n.t(".waste_carriers_engine.payment_status_forms.check.pending")
      redirect_to_correct_form
    end

    def respond_to_unsuccessful_payment
      GovpayCallbackService.new(order.payment_uuid, govpay_payment_status).process_payment

      form_error_message(GovpayPaymentDetailsService.payment_status(govpay_payment_status))
      return_to_payment_summary
    end

    def return_to_payment_summary
      @transient_registration.update!(workflow_state: "payment_summary_form")
      redirect_to_correct_form
    end

    def form_error_message(action)
      flash[:error] = I18n.t(".waste_carriers_engine.govpay_forms.#{action}.message")
    end
  end
end
