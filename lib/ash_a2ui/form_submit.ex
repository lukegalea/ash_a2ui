defmodule AshA2ui.FormSubmit do
  @moduledoc """
  A `:form`'s submit as the person goes through it (admin catalog 3.100):
  a question before it is sent, a blocking dialog while it runs, a dialog
  with a retry when it fails, a way out of the form, an action bar pinned
  to the foot of the page, and a submit held while a field the action
  requires, or one the surface marks `required` (3.103), is empty. The editable document's submit lifecycle (ADR 0014),
  on a form (ADR 0064); the wire shapes are the document's.

      component :form do
        context :contract
        update_action :send_for_signature
        fields [:vendor_signer_name, :vendor_signer_email, :pmc_signer_name, :pmc_signer_email, :message]
        submit_label "Send for signature"
        submit_while_empty false
        pin_action_bar true

        cancel_link do
          label "Cancel"
          page :contract
          live :navigate
        end

        confirm_submit do
          title "Send for signature?"
          body "%{vendor_signer_name} and %{pmc_signer_name} will each get an email to sign the contract."
        end

        submit_working do
          title "Sending for signature"
          body "Sending the contract to %{vendor_signer_name} and %{pmc_signer_name}…"
        end

        submit_failed do
          title "Couldn't send for signature"
          body "Nothing was sent. Your signers and message are still here."
          retry_label "Try again"
          back_label "Cancel"
        end
      end

  Every part is optional and sent only when declared, so a form without
  them keeps its wire. The admin catalog's `actionBar` draws them; the
  basic catalog's form submits at once, as before. A form with nested
  forms or steps draws the basic composition, so it declares none of them.

  `%{field}` in a dialog's title or body is the form field's value as it
  stands, filled in by the renderer (any field of the form; nothing else).
  The submit sent from the confirmation, and a retry, are the submit the
  button sends: nothing in the envelope says the person confirmed.
  """

  alias AshA2ui.{Component, ResolvedView}

  @placeholder ~r/%\{(\w+)\}/

  @doc "The surface's `:form` component, or `nil`."
  @spec form(ResolvedView.t()) :: Component.t() | nil
  def form(%ResolvedView{components: components}),
    do: Enum.find(components, &(&1.name == :form))

  @doc "The names in `text`'s `%{name}` placeholders, in order, each once."
  @spec placeholders(String.t() | nil) :: [String.t()]
  def placeholders(nil), do: []

  def placeholders(text) when is_binary(text) do
    @placeholder
    |> Regex.scan(text, capture: :all_but_first)
    |> List.flatten()
    |> Enum.uniq()
  end

  @doc """
  The declared texts of a form's dialogs that may name its fields, as
  `{entity, option, text}`: the confirmation's, the working dialog's and
  the failed dialog's title and body.
  """
  @spec field_texts(Component.t()) :: [{atom, atom, String.t()}]
  def field_texts(%Component{} = form) do
    for {entity, value} <- [
          confirm_submit: form.confirm_submit,
          submit_working: form.submit_working,
          submit_failed: form.submit_failed
        ],
        value,
        option <- [:title, :body],
        text = Map.get(value, option),
        is_binary(text),
        do: {entity, option, text}
  end

  @doc """
  The fields the form's submit waits on in `mode` (`:create` or `:edit`):
  with `submit_while_empty false`, the form's fields the action it runs in
  that mode refuses empty (`AshA2ui.RequiredInput`), and those the surface
  marks `required` (3.103) though the action takes them optional; otherwise
  none. In the form's field order.
  """
  @spec required_fields(ResolvedView.t(), :create | :edit) :: [atom]
  def required_fields(view, mode) do
    case form(view) do
      %Component{submit_while_empty: false, fields: fields} ->
        fields = fields || []
        action = if mode == :create, do: view.create_action, else: view.update_action
        refused = AshA2ui.RequiredInput.fields(view.resource, action, fields)
        Enum.filter(fields, &(&1 in refused or marked_required?(view, &1)))

      _submits_while_empty ->
        []
    end
  end

  @doc """
  Whether the surface marks the form field `name` required (`required true`
  on its `field` or `argument` entity, admin catalog 3.103).
  """
  @spec marked_required?(ResolvedView.t(), atom) :: boolean
  def marked_required?(view, name), do: match?(%{required: true}, view.fields[name])

  @doc """
  Whether the form declares `submit_while_empty false` (its panel state
  then carries the `required` paths).
  """
  @spec holds_while_empty?(ResolvedView.t()) :: boolean
  def holds_while_empty?(view), do: match?(%Component{submit_while_empty: false}, form(view))

  @doc "Whether the form declares a `submit_failed` dialog."
  @spec failed_dialog?(ResolvedView.t()) :: boolean
  def failed_dialog?(view), do: match?(%Component{submit_failed: %{}}, form(view))
end
