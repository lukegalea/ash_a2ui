# Working on ash_a2ui

Issues and PRs welcome at
[github.com/lukegalea/ash_a2ui](https://github.com/lukegalea/ash_a2ui).
Every payload-producing change must keep the schema-validation test suite
green (`mix test`) — the vendored A2UI 1.0 JSON Schemas in
`priv/a2ui/v1_0/` are the executable spec.

Run `bin/install-hooks` once per clone. Git then runs `.githooks/pre-push` before every push: it
runs `scripts/pre-ci --only push`, the static checks CI runs (compile with warnings as errors,
format, Credo, the Spark formatter and cheat sheets, unused dependencies, the Iron Laws judge and
the ADR register), inside the project's devenv shell when devenv is installed. CI runs its static
steps from the same script, so the hook and CI check the same list.

Decisions that bind this package are in [`docs/adr/`](../../docs/adr/README.md). A change to the
DSL, a catalog, the wire format or the JS/Elixir contract needs an ADR or an amendment
([ADR 0003](../../docs/adr/0003-adr-baseline-for-ash-extensions.md) sets the rule for every Ash
extension: a DSL surface or its own persistence or registry keeps ADRs; a leaf utility
keeps a README and usage rules only).

The JavaScript under `priv/js/` has its own tests (`test/js/`, plain
`node --test`, no npm dependencies): run them with `mix js.test` (or
`node --test test/js/*.test.mjs` directly; Node 18+).

The browser probes (`priv/js/probe/*_probe.mjs`) draw the real catalogs from recorded payloads in a headless
Chromium. `scripts/probes.sh` runs them all, or the ones it is given by name (`scripts/probes.sh manifest hub`), with
the Playwright and `@a2ui` runtime under `storybook/node_modules` (`npm ci --prefix storybook` first, and
`npm ci --prefix test/js` for the tour's Driver.js); CI runs them in the Storybook job.

The recorded payloads under `priv/js/probe/fixtures/` are written by the recorders beside them
(`MIX_ENV=test mix run priv/js/probe/record_<name>.exs`). `scripts/recordings-check.sh` runs every recorder and fails
when a fixture is not what the library writes today, naming the fixture and its recorder: record again and commit the
fixtures with the change. CI runs it.

`scripts/live-tests.sh` runs `test/live`: a page in a Chromium, over a LiveView connection, on records in a Postgres
that the script makes and removes. `mix test` leaves them out.

Agents: read [AGENTS.md](https://github.com/lukegalea/ash_a2ui/blob/main/AGENTS.md) before you change this repository. It links the agent constitution (`AGENT_PRINCIPLES.md`).
