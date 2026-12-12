defmodule AshA2ui.ContextForm do
  @moduledoc """
  A `:form` bound to a context: the form of a page about one record.

      context :order do
        resource MyApp.Order
        picker false
      end

      component :form do
        context :order
        label "Attach the signed copy"
        update_action :attach_copy
        fields [:copy, :note]
      end

  The form edits the record the context selected (a pickerless context
  opened with `?ctx[order]=<id>`, a `select_context` table, a picker). It
  has no task panel to open: whenever the context has a record, the form is
  open in edit mode and filled from it (`/ui/intent` `"edit"`, `/ui/panel`
  in edit mode with the record's id, `/form` the record's values); with
  none it is closed. A context selected or cleared later fills or closes
  it. There is no Cancel, no table row View or Edit and no Create: the
  record task actions (`start_create`, `view_record`, `start_edit`,
  `cancel_record_task`) are refused on such a surface.

  `submit_form` runs the form's `update_action` on the context's record,
  read again as the actor through the context's read
  (`AshA2ui.ContextRunner.fetch_selected/6`, its dependency filter
  included). The `recordId` the client sends is ignored: the record is
  whichever one the context selects, and the read decides whether the actor
  may see it. The values are cast like any form submit's (the action's
  accepted inputs only, never an atom from the client), and upload fields
  (`AshA2ui.Upload`) take their files the same way. After a success the
  form stays open, filled again from the record as the action left it, and
  the context's `:detail` components read the record again. See ADR 0019.
  """

  alias AshA2ui.ActionHandler
  alias AshA2ui.ContextRunner
  alias AshA2ui.Experience
  alias AshA2ui.ResolvedView

  @doc "Whether `view`'s form edits a context's record."
  @spec context_form?(ResolvedView.t()) :: boolean
  def context_form?(%ResolvedView{form_context: context}), do: not is_nil(context)

  @doc """
  Reads the record the form's context selects, as `ash_opts`' actor, with
  the loads the form needs. `:none` when the context has no record
  selected (or the surface's form is not bound to one), `:not_found` when
  the read finds none.
  """
  @spec fetch(ResolvedView.t(), ContextRunner.selected(), keyword) ::
          {:ok, Ash.Resource.record()} | :none | :not_found | {:error, term}
  def fetch(%ResolvedView{form_context: nil}, _selected, _ash_opts), do: :none

  def fetch(view, selected, ash_opts) do
    case Map.get(selected, view.form_context) do
      %{value: value} ->
        ContextRunner.fetch_selected(
          view,
          view.contexts[view.form_context],
          value,
          selected,
          ash_opts,
          ResolvedView.form_loads(view)
        )

      nil ->
        :none
    end
  end

  @doc """
  The form's state for `record` (or `nil`, nothing selected), as `%{path =>
  value}`: `/form`, `/ui/intent`, `/ui/panel` and, with searchable selects,
  `/select`. With a record the form is open in edit mode on it; without one
  it is closed and empty.
  """
  @spec state(ResolvedView.t(), Ash.Resource.record() | nil) :: %{String.t() => term}
  def state(view, nil) do
    %{
      "/form" => ResolvedView.initial_form(view),
      "/ui/intent" => "browse",
      "/ui/panel" => Experience.panel_state(:hidden)
    }
    |> put_select(ResolvedView.select_state(view))
  end

  def state(view, record) do
    {form, select} = ActionHandler.form_values(view, record)

    %{
      "/form" => form,
      "/ui/intent" => "edit",
      "/ui/panel" => Experience.panel_state(:edit, view, record.id)
    }
    |> put_select(select)
  end

  defp put_select(state, select) when select in [nil, %{}], do: state
  defp put_select(state, select), do: Map.put(state, "/select", select)
end
