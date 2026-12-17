# Development environment for this package: the BEAM CI tests on (OTP 27, Elixir 1.20), Node for the JS tests and the
# Storybook, and a Chromium for its browser tests. mix and hex state stay inside the project. `devenv shell`, or
# `direnv allow` with the .envrc.
{ pkgs, config, ... }:

let
  beam = pkgs.beam.packages.erlang_27;
  stateDir = config.devenv.state;
in
{
  name = "ash_a2ui";

  languages.erlang = {
    enable = true;
    package = beam.erlang;
  };

  languages.elixir = {
    enable = true;
    package = beam.elixir_1_20;
  };

  languages.javascript = {
    enable = true;
    package = pkgs.nodejs_24;
  };

  # Postgres has no service here: scripts/live-tests.sh makes one of its own and removes it.
  packages = [ pkgs.chromium pkgs.postgresql_18 ];

  env = {
    MIX_HOME = "${stateDir}/mix";
    HEX_HOME = "${stateDir}/hex";
    ERL_AFLAGS = "-kernel shell_history enabled";
    # Playwright's own browser is built for other systems, so the Storybook tests use this one.
    STORYBOOK_CHROMIUM = "${pkgs.chromium}/bin/chromium";
    PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD = "1";
    STORYBOOK_DISABLE_TELEMETRY = "1";
  };

  enterShell = ''
    mkdir -p "$MIX_HOME" "$HEX_HOME"
    export PATH="$MIX_HOME/bin:$MIX_HOME/escripts:$HEX_HOME/bin:$PATH"
    # A BEAM sizes its port table from the fd limit; an unlimited one costs gigabytes per VM.
    if [ "$(ulimit -Hn)" = unlimited ] || [ "$(ulimit -Hn)" -gt 65536 ]; then
      ulimit -n 65536
    fi
  '';
}
