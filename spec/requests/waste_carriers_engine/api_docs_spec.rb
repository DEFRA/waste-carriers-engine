# frozen_string_literal: true

require "rails_helper"

module WasteCarriersEngine
  RSpec.describe "API docs" do

    describe "GET /fo/api/v1/docs/" do
      it "serves the docs home page" do
        get "/fo/api/v1/docs/"

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Waste Carriers Registration")
      end
    end

    describe "GET /fo/api/v1/docs/API-reference.html" do
      it "serves the API reference" do
        get "/fo/api/v1/docs/API-reference.html"

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("/registrations/{reg_identifier}")
      end
    end

    describe "GET a file that does not exist under the docs path" do
      it "falls through to the routes, which do not match it" do
        expect { get "/fo/api/v1/docs/does-not-exist.html" }.to raise_error(ActionController::RoutingError)
      end
    end

    describe "GET /api/v1/docs" do
      it "redirects to the same path with a trailing slash" do
        get "/api/v1/docs"

        expect(response).to redirect_to("/api/v1/docs/")
      end
    end
  end
end
