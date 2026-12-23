# Localizing ash_a2ui

Text is translated in the domain of whoever owns it:

- **The library's own text** (buttons, pagination, empty states, panel
  titles, action feedback) ships as a gettext catalog,
  `priv/gettext/ash_a2ui.pot`.
- **Your display text** (declared labels, help, descriptions, placeholders,
  empty states, enum and choice labels, board lane headings, canvas
  registry labels, and the labels ash_a2ui derives from field, action and
  component names) is yours. They are
  looked up in the `a2ui_metadata` domain, and
  `mix ash_a2ui.gettext.extract_metadata` writes them to your
  `priv/gettext/a2ui_metadata.pot`.

Nothing is translated unless you pass a translator, so existing output does
not change.

1. Copy the library catalog into your app: `mix ash_a2ui.gen.gettext`. To
   keep one domain, merge it into an existing one instead:
   `mix ash_a2ui.gen.gettext --domain default`.
2. Extract your labels: `mix ash_a2ui.gettext.extract_metadata`. It renders
   every surface of your app with the code that runs at request time (no
   data is read), so its msgids are the text a reader sees. Add
   `mix ash_a2ui.gettext.extract_metadata --check-up-to-date` to CI.
3. `mix gettext.merge priv/gettext --locale fr`, then fill in the
   `msgstr`s of both domains.
4. Pass the backend and the reader's locale to every call:

   ```elixir
   l10n = [gettext_backend: {MyAppWeb.Gettext, "ash_a2ui"}, locale: "fr"]

   AshA2ui.Info.build_surface(MyApp.UI.TicketUI, [actor: user] ++ l10n)
   AshA2ui.ActionHandler.handle(MyApp.UI.TicketUI, envelope, [actor: user] ++ l10n)
   ```

   or, in a LiveView:

   ```elixir
   use AshA2ui.LiveRenderer,
     ui: MyApp.UI.TicketUI,
     actor_fn: & &1.assigns.current_user,
     locale_fn: & &1.assigns.locale,
     gettext_backend: {MyAppWeb.Gettext, "ash_a2ui"}
   ```

`locale:` is always explicit: ash_a2ui never reads the ambient Gettext
locale. The `{backend, domain}` domain is the library's; labels use
`metadata_domain:` (default `"a2ui_metadata"`). For a translation layer that
is not Gettext, pass `gettext_fn: {Module, :function}` instead: when
`function/4` is exported it is called as
`function(msgid, bindings, locale, meta)`, and `meta[:domain]` (`"ash_a2ui"`,
the metadata domain, or Ash's errors domain) and `meta[:context]` (a
`msgctxt`: `"enum:<module>"` or `"one_of:<field>"` for a value's label,
`"select_context"` for a context's row button) tell the messages apart. Ids, paths, enum and option
values, action and field names and record data are never translated, and a
missing translation falls back to the English text. ash_a2ui does not depend
on `:gettext`; your app does. The
localization usage rules ([`usage-rules/localization.md`](../../usage-rules/localization.md)) have the details.
Ash's own field error messages are looked up by their own msgid in the
`errors` domain (`errors_domain:` to change it), where
`mix ash.gen.gettext --domain errors` merges Ash's catalog.
