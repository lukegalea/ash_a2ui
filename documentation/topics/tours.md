# Tours

A tour walks a reader through one surface: it highlights a control, says what
to do with it, and moves to the next. `priv/js/ash_a2ui_tour.js` plays one with
[Driver.js](https://driverjs.com) (MIT, pinned at 1.4.0). It is the renderer
half: the tour is data the host builds (for example from a proven journey with
`AshJourneys.Tour.for_surface/5` in ash_journeys), and the host starts it.

**Start it from `showMe`.** A `helpArticle`'s `showMe` sends its action as an
`ashAction`. The LiveView that handles the action pushes the tour:

```elixir
push_event(socket, "a2ui:tour", %{tour: tour, options: %{}})
```

Import the hook from `priv/js/ash_a2ui_tour.js` (`AshA2uiTour`, event
`"a2ui:tour"`) and register it once per page, on any element. It is not in
`priv/js/hooks.js`: a bundler resolves every import there at build time, so
listing it would make every host that imports `hooks.js` install Driver.js.
The host owns the `driver.js` dependency and its stylesheet
(`driver.js/dist/driver.css`), as it owns `lit` and `mermaid`.
Nothing else in the package imports the tour module, so a surface that never
starts a tour loads none of it. Bundled and minified, the player and Driver.js
come to about 25 KB (8 KB gzipped), with 4 KB of Driver.js CSS.

**The tour data** is `%{locale, steps, continues}`. A step is `%{name, title,
body, anchor}`: `title` and `body` (a list of `%{type: "say" | "note", text}`)
are the words, all of them the host's, and `anchor` says where the step points:

```elixir
%{selector: "[data-a2ui-field='/form/name']", shadow: false, row: nil}
```

`selector` and `shadow` come from the surface's manifest (`AshA2ui.Manifest`
`locators`: the attribute a control carries, and whether such elements sit in
a shadow root). With `shadow: false` only the document is searched; with
`shadow: true`, every open shadow root below it. The player resolves each
anchor itself and gives Driver.js the element, because Driver.js looks a
string selector up with `document.querySelector`, which never enters a shadow
root. A `row` (`%{selector, visible_only}`) points at a control on a table row:
the first visible row that holds it is used. A step with no anchor shows its
words without a highlight; a row step on a table with no visible rows shows
them with a note that there is no row yet. `continues`, when set, is said on
the last step.

**An anchor that does not resolve stops the tour.** Every anchor is resolved
before the first step is shown. One that matches nothing, or more than one
element, shows a message and draws no highlight. The message carries
`data-a2ui-tour-error="missing"` or `"ambiguous"` (`"invalid"` for malformed
tour data) and `data-a2ui-tour-step="<step name>"`, so a test can check for it.
A step is never skipped.

**Options.** `options` are Driver.js options, passed through over a few
defaults (`showProgress`, and the button and progress words in the tour's
`locale`, English and French). Nothing is re-modelled:
`playTour(tour, options)` is `driver({...defaults, ...options, steps})`.

`priv/js/probe/tour_probe.mjs` is the browser check (Chromium, two Lit
elements one inside the other's shadow root); `mix js.test` covers the rest.
