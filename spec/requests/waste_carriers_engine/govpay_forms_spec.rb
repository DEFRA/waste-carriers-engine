# frozen_string_literal: true

require "webmock/rspec"
require "rails_helper"

module WasteCarriersEngine
  RSpec.describe "GovpayForms" do
    let(:govpay_host) { "https://publicapi.payments.service.gov.uk" }
    let(:order) { transient_registration.finance_details.orders.first }
    let(:order_key) { "#{Rails.configuration.govpay_merchant_code}^#{order.order_code}" }

    before do
      allow(Rails.configuration).to receive(:govpay_merchant_code).and_return("some_merchant_code")

      allow(Airbrake).to receive(:notify)
    end

    context "when a valid transient registration exists" do
      let(:transient_registration) do
        create(:renewing_registration,
               :has_required_data,
               :has_addresses,
               :has_conviction_search_result,
               :has_key_people,
               workflow_state: "govpay_form",
               workflow_history: ["payment_summary_form"])
      end
      let(:token) { transient_registration[:token] }

      describe "#new" do

        before do
          allow(GovpayPaymentService).to receive(:new).and_call_original

          stub_request(:any, /.*#{govpay_host}.*/).to_return(
            status: 200,
            body: File.read("./spec/fixtures/files/govpay/get_payment_response_created.json")
          )
        end

        it "creates a new finance_details" do
          expect(transient_registration.reload.finance_details).not_to be_present
          get new_govpay_form_path(token)
          expect(transient_registration.reload.finance_details).to be_present
        end

        it "redirects to govpay" do
          get new_govpay_form_path(token)
          expect(response.location).to include("https://www.payments.service.gov.uk")
        end

        it "populates govpay_id on the order" do
          get new_govpay_form_path(token)
          expect(transient_registration.reload.finance_details.orders[0].govpay_id).to be_present
        end

        # Guard against page reloads
        context "when the govpay form is reloaded" do
          before do
            get new_govpay_form_path(token)
            get new_govpay_form_path(token)
          end

          it "calls the Gov.UK Pay API only once" do
            expect(GovpayPaymentService).to have_received(:new).exactly(:once)
          end
        end

        context "when a second request arrives during the Govpay request" do
          let(:second_session) { open_session }

          before do
            second_request_sent = false

            stub_request(:post, %r{/payments\z}).to_return do
              unless second_request_sent
                second_request_sent = true
                second_session.get new_govpay_form_path(token)
              end

              { status: 200, body: File.read("./spec/fixtures/files/govpay/create_payment_created_response.json") }
            end

            get new_govpay_form_path(token)
          end

          it "creates only one Govpay payment" do
            expect(a_request(:post, %r{/payments\z})).to have_been_made.once
          end

          it "shows the in progress page to the second request" do
            expect(second_session.response.body).to include("Setting up your payment")
          end
        end

        context "when a payment has just been requested" do
          before do
            transient_registration.update(temp_govpay_requested_at: Time.current)
            get new_govpay_form_path(token)
          end

          it "shows the in progress page" do
            expect(response.body).to include("Setting up your payment")
          end

          it "refreshes the page" do
            expect(response.headers["Refresh"]).to eq("2")
          end
        end

        context "when a previous request has expired" do
          before do
            transient_registration.update(temp_govpay_requested_at: 3.minutes.ago)
            get new_govpay_form_path(token)
          end

          it "redirects to govpay" do
            expect(response.location).to include("https://www.payments.service.gov.uk")
          end
        end

        context "when a previous payment was cancelled or failed" do
          let(:payment_details_service) { instance_double(GovpayPaymentDetailsService) }

          RSpec.shared_examples "allows retry after unsuccessful payment" do
            before do
              transient_registration.prepare_for_payment(:govpay)
              transient_registration.update(temp_govpay_next_url: "https://www.payments.service.gov.uk/secure/test")

              allow(GovpayPaymentDetailsService).to receive(:new).and_return(payment_details_service)
              allow(payment_details_service).to receive(:govpay_payment_status).and_return(payment_status)
              allow(GovpayPaymentService).to receive(:new).and_call_original
            end

            it "allows a new payment to be created" do
              get new_govpay_form_path(token)
              expect(GovpayPaymentService).to have_received(:new).at_least(:once)
            end

            it "redirects to govpay" do
              get new_govpay_form_path(token)
              expect(response.location).to include("https://www.payments.service.gov.uk")
            end

            it "clears the previous govpay url before calling govpay" do
              next_url_during_request = :not_requested
              stub_request(:post, %r{/payments\z}).to_return do
                next_url_during_request = transient_registration.reload.temp_govpay_next_url
                { status: 200, body: File.read("./spec/fixtures/files/govpay/create_payment_created_response.json") }
              end

              get new_govpay_form_path(token)
              expect(next_url_during_request).to be_nil
            end
          end

          context "with cancelled status" do
            let(:payment_status) { Payment::STATUS_CANCELLED }

            it_behaves_like "allows retry after unsuccessful payment"
          end

          context "with error status" do
            let(:payment_status) { Payment::STATUS_ERROR }

            it_behaves_like "allows retry after unsuccessful payment"
          end

          context "with failed status" do
            let(:payment_status) { Payment::STATUS_FAILED }

            it_behaves_like "allows retry after unsuccessful payment"
          end
        end

        context "when the transient_registration is a new registration" do
          let(:transient_registration) do
            create(:new_registration,
                   :has_addresses,
                   contact_email: "bar.baz@example.com",
                   workflow_state: "govpay_form",
                   temp_cards: 2)
          end

          it "creates a new finance_details" do
            expect(transient_registration.reload.finance_details).not_to be_present
            get new_govpay_form_path(token)
            expect(transient_registration.reload.finance_details).to be_present
          end
        end

        context "when there is an error setting up the govpay url" do
          let(:govpay_service) { instance_double(GovpayPaymentService) }

          before do
            allow(GovpayPaymentService).to receive(:new).and_return(govpay_service)
            allow(govpay_service).to receive(:prepare_for_payment).and_return(:error)
          end

          it "redirects to payment_summary_form" do
            get new_govpay_form_path(token)
            expect(response).to redirect_to(new_payment_summary_form_path(token))
          end

          it "clears temp_govpay_requested_at" do
            get new_govpay_form_path(token)
            expect(transient_registration.reload.temp_govpay_requested_at).to be_nil
          end
        end

        context "when building the finance details raises an error" do
          before do
            allow(BuildRenewalFinanceDetailsService).to receive(:run).and_raise(StandardError)
          end

          it "clears temp_govpay_requested_at" do
            get new_govpay_form_path(token)
            expect(transient_registration.reload.temp_govpay_requested_at).to be_nil
          end
        end
      end

      describe "#payment_callback" do
        let(:govpay_host) { "https://publicapi.payments.service.gov.uk" }
        let(:payment_service) { instance_double(GovpayPaymentService) }
        let(:payment_details_service) { instance_double(GovpayPaymentDetailsService) }

        before do
          allow(Rails.configuration).to receive(:govpay_url).and_return(govpay_host)
          allow(GovpayPaymentService).to receive(:new).and_return(payment_service)
          allow(payment_service).to receive(:prepare_for_payment)
          allow(GovpayPaymentDetailsService).to receive(:new).and_return(payment_details_service)
          allow(payment_details_service).to receive(:govpay_payment_status).and_return(govpay_status)

          transient_registration.prepare_for_payment(:govpay)
        end

        context "when govpay status is success" do
          let(:govpay_status) { Payment::STATUS_SUCCESS }

          context "when the payment_uuid is valid and the balance is paid" do

            it "adds a new payment to the registration" do
              expect { get payment_callback_govpay_forms_path(token, order.payment_uuid) }
                .to change { transient_registration.reload.finance_details.payments.count }.from(0).to(1)
            end

            it "redirects to renewal_complete_form" do
              get payment_callback_govpay_forms_path(token, order.payment_uuid)

              expect(response).to redirect_to(new_renewal_complete_form_path(token))
            end

            it "is idempotent" do
              expect do
                get payment_callback_govpay_forms_path(token, order.payment_uuid)
                get payment_callback_govpay_forms_path(token, order.payment_uuid)
                transient_registration.reload
              end.to change { transient_registration.finance_details.payments.count }.from(0).to(1)
            end

            it "does not log an error" do
              get payment_callback_govpay_forms_path(token, order.payment_uuid)

              expect(Airbrake).not_to have_received(:notify)
            end

            context "when it has been flagged for conviction checks" do
              before { transient_registration.conviction_sign_offs = [build(:conviction_sign_off)] }

              it "redirects to renewal_received_pending_conviction_form" do
                get payment_callback_govpay_forms_path(token, order.payment_uuid)

                expect(response).to redirect_to(new_renewal_received_pending_conviction_form_path(token))
              end
            end
          end

          context "when the payment uuid is invalid" do
            before do
              stub_request(:any, %r{.*#{govpay_host}/payments}).to_return(
                status: 200,
                body: File.read("./spec/fixtures/files/govpay/get_payment_response_not_found.json")
              )

              get payment_callback_govpay_forms_path(token, "invalid_uuid")
            end

            it "does not create a payment" do
              expect(transient_registration.reload.finance_details.payments.first).to be_nil
            end

            it "redirects to payment_summary_form" do
              expect(response).to redirect_to(new_payment_summary_form_path(token))
            end

            it "notifies Airbrake" do
              expect(Airbrake)
                .to have_received(:notify)
                .with("Invalid Govpay response: Cannot find matching order", { payment_uuid: "invalid_uuid" })
            end
          end
        end

        context "with pending govpay statuses" do

          RSpec.shared_examples "payment is pending" do

            context "when the payment uuid is valid" do
              before do
                govpay_id = SecureRandom.hex(22)
                order.update!(govpay_id: govpay_id)
              end

              it "creates a payment" do
                expect { get payment_callback_govpay_forms_path(token, order.payment_uuid) }
                  .to change { transient_registration.reload.finance_details.payments.count }.by(1)
              end

              it "redirects to renewal_received_pending_govpay_payment_form" do
                get payment_callback_govpay_forms_path(token, order.payment_uuid)
                expect(response).to redirect_to(new_renewal_received_pending_govpay_payment_form_path(token))
              end
            end

            context "when the payment uuid is invalid" do
              it "redirects to payment_summary_form" do
                get payment_callback_govpay_forms_path(token, "invalid_payment_uuid")
                expect(response).to redirect_to(new_payment_summary_form_path(token))
              end
            end
          end

          context "when govpay status is created" do
            let(:govpay_status) { Payment::STATUS_CREATED }

            it_behaves_like "payment is pending"
          end

          context "when govpay status is started" do
            let(:govpay_status) { Payment::STATUS_STARTED }

            it_behaves_like "payment is pending"
          end

          context "when govpay status is submitted" do
            let(:govpay_status) { Payment::STATUS_SUBMITTED }

            it_behaves_like "payment is pending"
          end
        end

        context "with unsuccessful govpay statuses" do

          RSpec.shared_examples "payment is unsuccessful but no error" do

            it "redirects to payment_summary_form" do
              get payment_callback_govpay_forms_path(token, order.payment_uuid)

              expect(response).to redirect_to(new_payment_summary_form_path(token))
            end

            it "does not log an error" do
              get payment_callback_govpay_forms_path(token, order.payment_uuid)

              expect(Airbrake).not_to have_received(:notify)
            end
          end

          RSpec.shared_examples "payment is unsuccessful with an error" do

            it "redirects to payment_summary_form" do
              get payment_callback_govpay_forms_path(token, order.payment_uuid)

              expect(response).to redirect_to(new_payment_summary_form_path(token))
            end

            it "logs an error" do
              get payment_callback_govpay_forms_path(token, order.payment_uuid)

              expect(Airbrake).to have_received(:notify).at_least(:once)
            end
          end

          context "with cancelled status" do
            let(:govpay_status) { Payment::STATUS_CANCELLED }

            it_behaves_like "payment is unsuccessful but no error"

            it "clears temp_govpay_requested_at" do
              transient_registration.update(temp_govpay_requested_at: Time.current)
              get payment_callback_govpay_forms_path(token, order.payment_uuid)
              expect(transient_registration.reload.temp_govpay_requested_at).to be_nil
            end
          end

          context "with failure status" do
            let(:govpay_status) { Payment::STATUS_FAILED }

            it_behaves_like "payment is unsuccessful but no error"
          end

          context "with an error status" do
            let(:govpay_status) { "not_found" }

            it_behaves_like "payment is unsuccessful with an error"
          end
        end

        context "with an invalid success status" do
          before { allow(GovpayValidatorService).to receive(:valid_govpay_status?).and_return(false) }

          let(:govpay_status) { Payment::STATUS_SUCCESS }

          it_behaves_like "payment is unsuccessful with an error"
        end

        context "with an invalid failure status" do
          before { allow(GovpayValidatorService).to receive(:valid_govpay_status?).and_return(false) }

          let(:govpay_status) { Payment::STATUS_CANCELLED }

          it_behaves_like "payment is unsuccessful with an error"
        end
      end
    end
  end
end
