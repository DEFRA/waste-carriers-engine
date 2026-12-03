# frozen_string_literal: true

require "govuk_tech_docs"

GovukTechDocs.configure(self)

set :build_dir, "../public/fo/api/v1/docs"

set :relative_links, true
activate :relative_assets
