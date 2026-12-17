# frozen_string_literal: true

module WasteCarriersEngine
  class PaymentMethodConfirmationFormsController < ::WasteCarriersEngine::FormsController
    def new
      super(PaymentMethodConfirmationForm, "payment_method_confirmation_form")
    end

    def create
      return unless set_up_form(form_class: PaymentMethodConfirmationForm, form: "payment_method_confirmation_form",
                                token: params[:token])
      return render(:new) unless @payment_method_confirmation_form.submit(transient_registration_attributes)

      @transient_registration.next_state!
      initiate_padlock_payment if @transient_registration.workflow_state == "payment_status_form"

      redirect_to_correct_form
    end

    private

    def transient_registration_attributes
      params.fetch(:payment_method_confirmation_form, {}).permit(:temp_confirm_payment_method)
    end

    def initiate_padlock_payment
      @transient_registration.prepare_for_payment(:govpay, current_user)
      order = @transient_registration.finance_details.orders.first

      PadlockPaymentService.new(@transient_registration, order, current_user).initiate
    rescue StandardError => e
      Rails.logger.error "Error sending payment to Padlock: #{e.class}: #{e.message}"
      @transient_registration.update!(workflow_state: "payment_summary_form")
      flash[:error] = I18n.t(".waste_carriers_engine.payment_method_confirmation_forms.create.padlock_error")
    end
  end
end
