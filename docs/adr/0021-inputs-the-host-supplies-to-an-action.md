# 0021. Inputs the host supplies to an action: passed per call on the server, merged last

- Status: proposed
- Date: 2026-12-11
- Builds on: [0007](0007-authorization-has-no-side-channel.md) (the host supplies the actor
  through hooks), [0009](0009-untrusted-input-names-things-and-the-server-resolves-them.md)
  (client input names things, the server resolves them), [0017](0017-form-fields-that-take-files.md)
  and [0018](0018-a-carried-document-page-that-takes-files.md) (files merged into the action's
  params on the server) and [0001](0001-custom-component-catalogs.md) section 8 (an additive
  minor, admin catalog 3.49.0).

## Context

Some of an action's inputs come from the page, not the person: the browser's user agent kept
with a signature, the channel a request came through, an id the host page already holds. A form
sends only what is in `/form`, and the handler casts every input the action accepts from it, so
the only way to get such a value to the action was a hidden field the client (any client) can
set, or a hand-written LiveView (#236). An editable document's source already returns `inputs`
for its action, but it is called with the document's context, not the page's, and a form has no
source.

Three places were weighed:

- **In the surface build** (`build_surface(..., inputs: ...)`), kept in the data model. The
  values would travel to the browser and back: the thing to avoid.
- **In the DSL**, as a function of the record or actor. Neither knows the page (a socket's
  connect info, a session value).
- **Per call, on the server**: the transport hands the handler the inputs with the call, as it
  hands it the actor and the files.

## Decision

1. **`AshA2ui.ActionHandler.handle/3` takes `:inputs`**, `%{action => %{input => value}}` with
   atom keys. Anything else raises: it is the host's code, not the client's.
2. **They reach the form's action and the document's action only.** On `submit_form` (and a
   stepped form's `wizard_next`, which builds the same changeset, so Next checks what Submit
   writes) the form's action gets its entry; on `document_submit` the document's action gets its
   own, over the source's `inputs`. No other call reads them, and an entry for another action is
   ignored.
3. **They are merged last, over the client's values.** The client's values are cast first (the
   action's accepted inputs, by known names), the files added (ADR 0017, 0018), then the host's
   inputs. A client that sends the same key never sets it. A document's pending list and
   confirmation are still put after them, as before.
4. **`AshA2ui.LiveRenderer` takes `:inputs_fn`**, `socket -> map`, mirroring `:page_fn`. It is
   called on every action call, main surface and `:surfaces` alike, and its result is passed as
   `:inputs`. Nothing of it is sent to the browser.

## Consequences

- Admin catalog 3.49.0, additive and server-only: no component or property changes.
- A host value that must not be forged reaches the action without a field. The action still
  decides what it accepts: an input the action does not take fails as Ash fails it.
- `inputs_fn` runs once per call; a host that needs an expensive value computes it at mount and
  keeps it in an assign.
- Row actions, field actions and bulk actions do not read `:inputs`. A later change can extend
  them if a page needs it.
