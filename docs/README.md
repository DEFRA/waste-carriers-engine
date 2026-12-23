# Waste Carriers Registration API documentation

The API documentation, built with the [Tech Docs Template](https://github.com/alphagov/tech-docs-template) ([documentation](https://alphagov.github.io/tech-docs-gem/)).

- Pages: `source/*.html.md.erb`
- OpenAPI specification (rendered by the `api>` tag on the API reference page): `openapi/waste-carriers-api.yaml`
- Configuration: `config/tech-docs.yml` and `config.rb`

## How it is served

The site is built into `../public/fo/api/v1/docs`, and the built files are committed. The engine serves them with `Rack::Static` (see `lib/waste_carriers_engine/engine.rb`), so the front office serves the docs at `/fo/api/v1/docs/`. Middleman is not needed in production.

## Making changes

After changing anything in `docs/`, rebuild and commit the result. CI fails if the committed build is out of date.

From the engine's `docs` folder (in Vagrant: `/vagrant/waste-carriers-engine/docs`):

```sh
bundle install
bundle exec middleman build
```

To preview while editing, run `bundle exec middleman server` and open `http://localhost:4567`.
