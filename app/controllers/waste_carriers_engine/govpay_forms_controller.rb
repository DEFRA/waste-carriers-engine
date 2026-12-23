# frozen_string_literal: true

module WasteCarriersEngine
  # rubocop:disable-next Metrics/ClassLength
  class GovpayFormsController < ::WasteCarriersEngine::FormsController
    include UnsubmittableForm
    include CanAddDebugLogging

    GOVPAY_REQUEST_TIMEOUT = 2.minutes

    def new
      return unless super(GovpayForm, "govpay_form")

      payment_info = prepare_for_payment
      DetailedLogger.warn "payment_info: #{payment_info}"

      case payment_info
      when :error
        @transient_registration.unset(:temp_govpay_requested_at)
        flash[:error] = I18n.t(".waste_carriers_engine.govpay_forms.new.setup_error")
        go_back
      when :in_progress
        response.headers["Refresh"] = "2"
        render :in_progress
      else
        govpay_next_url = payment_info[:url]
        # Store the URL in case the form is reloaded
        @transient_registration.update(temp_govpay_next_url: govpay_next_url)

        redirect_to govpay_next_url, allow_other_host: true
      end
    end

    def payment_callback
      find_or_initialize_transient_registration(params[:token])
      DetailedLogger.warn "payment_callback transient_registration: #{@transient_registration&.reg_identifier}"
      DetailedLogger.warn "payment_callback govpay payment status: #{govpay_payment_status}"

      process_govpay_payment_status(govpay_payment_status)
    rescue StandardError => e
      log_transient_registration_details("Error in payment callback", e, @transient_registration)
      Rails.logger.warn "Govpay payment callback error for payment uuid \"#{params[:uuid]}\": #{e}"
      Airbrake.notify(e, message: "Govpay callback error for payment uuid", payment_uuid: params[:uuid])
      flash[:error] = I18n.t(".waste_carriers_engine.govpay_forms.error")
      go_back
    end

    private

    def order
      @transient_registration.finance_details&.orders&.first
    end

    def govpay_payment_status
      @govpay_payment_status ||= GovpayPaymentDetailsService.new(
        payment_uuid: order.payment_uuid,
        is_moto: WasteCarriersEngine.configuration.host_is_back_office?
      ).govpay_payment_status
    end

    def govpay_payment_in_progress?
      return false if order&.govpay_id.blank? || @transient_registration.temp_govpay_next_url.blank?

      [Payment::STATUS_CANCELLED, Payment::STATUS_ERROR, Payment::STATUS_FAILED].exclude?(govpay_payment_status)
    end

    def process_govpay_payment_status(govpay_payment_status)
      govpay_payment_application_status = GovpayPaymentDetailsService.payment_status(govpay_payment_status)
      DetailedLogger.warn "Govpay payment status in application terms: #{govpay_payment_application_status}"
      @transient_registration.with_lock do
        case govpay_payment_application_status
        when :success, :pending
          respond_to_acceptable_payment(govpay_payment_status)
        else
          respond_to_unsuccessful_payment(govpay_payment_status)
        end
      end
    end

    def prepare_for_payment
      # Don't call govpay if a payment is already in progress
      return { url: @transient_registration.temp_govpay_next_url } if govpay_payment_in_progress?
      return :in_progress unless mark_govpay_payment_requested

      create_govpay_payment
    end

    def create_govpay_payment
      @transient_registration.prepare_for_payment(:govpay, current_user)
      govpay_service = GovpayPaymentService.new(@transient_registration, order, current_user)
      govpay_service.prepare_for_payment
    rescue StandardError
      @transient_registration.unset(:temp_govpay_requested_at)
      raise
    end

    def mark_govpay_payment_requested
      TransientRegistration
        .where(_id: @transient_registration.id)
        .any_of({ temp_govpay_requested_at: nil }, { :temp_govpay_requested_at.lt => GOVPAY_REQUEST_TIMEOUT.ago })
        .update("$set" => { temp_govpay_requested_at: Time.current }, "$unset" => { temp_govpay_next_url: "" })
        .modified_count == 1
    end

    def respond_to_acceptable_payment(action)
      valid = valid_transient_registration?
      DetailedLogger.warn "Responding to accepted payment, action #{action}, TR valid: #{valid}"
      return unless valid

      govpay_callback_service = create_govpay_callback_service(action)

      if govpay_callback_service.process_payment
        log_and_send_govpay_response(true, action)
        @transient_registration.next!
        redirect_to_correct_form
      else
        handle_invalid_response(action)
      end
    end

    def respond_to_unsuccessful_payment(action)
      valid = valid_transient_registration?
      DetailedLogger.warn "Responding to unsuccessful payment, action #{action}, TR valid: #{valid}"
      return unless valid

      @transient_registration.unset(:temp_govpay_requested_at)
      govpay_callback_service = create_govpay_callback_service(action)

      if govpay_callback_service.process_payment
        log_and_send_govpay_response(true, action)
        form_error_message(action)
        go_back
      else
        handle_invalid_response(action)
      end
    end

    def create_govpay_callback_service(action)
      GovpayCallbackService.new(params[:uuid], action)
    end

    def handle_invalid_response(action)
      log_and_send_govpay_response(false, action)
      form_error_message(action, :invalid_response)
      go_back
    end

    def valid_transient_registration?
      setup_checks_pass?
    end

    def log_and_send_govpay_response(is_valid, action)
      return if is_valid && action != "error"

      valid_text = is_valid ? "Valid" : "Invalid"
      title = "#{valid_text} Govpay response: #{action}"
      Rails.logger.warn [title, "Params:", params.to_json].join("\n")
      Airbrake.notify(title, error_message: params)
    end

    def form_error_message(action, type = :message)
      action = GovpayPaymentDetailsService.payment_status(action)
      flash[:error] = I18n.t(".waste_carriers_engine.govpay_forms.#{action}.#{type}")
    end
  end
end
