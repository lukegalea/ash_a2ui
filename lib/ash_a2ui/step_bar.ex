defmodule AshA2ui.StepBar do
  @moduledoc """
  A surface's step bar (`step_bar`, admin catalog 3.37): the bar pinned to
  the bottom of a page that is one step of a flow, holding the step's way
  back and its ways on.

  At the start, an optional `previous` link. At the end, the
  `step_action`s in order: the secondary ones, then the `separator`
  ("or") when one is declared and both kinds are there, then the primary
  ones. Each step action is a navigation (`href` or `page`, optionally
  `live`, like a breadcrumb step) or an action (`run`).

  An action can need a selected row: `selection` names a `:table` declared
  `select_row true`, whose selected row the client keeps at
  `/ui/selected/<table>` (`selected_path/1`), the whole row or `nil`. While
  nothing is selected the action is drawn disabled. With a selection:

    * `href_field` reads the address from the selected row's field;
    * `run` runs one of that table's `row_actions` on the selected row,
      through the `"invoke"` envelope a row's own button sends (the server
      re-reads the record as the actor and enforces the allowlist).

  ## Component

  One `stepBar` component, `step_bar`, the last child of the entityPage:

      %{
        "id" => "step_bar",
        "component" => "stepBar",
        "label" => "Step actions",
        "previous" => %{"label" => "Previous: Choose a template", "href" => "/records/new"},
        "separator" => "or",
        "actions" => [
          %{"name" => "blank", "label" => "Start blank", "variant" => "secondary",
            "href" => "/records/new/details"},
          %{"name" => "proceed", "label" => "Proceed with selected", "variant" => "primary",
            "selection" => "/ui/selected/table", "hrefPath" => "_step_proceed"}
        ]
      }

  An action's emphasis can follow a table's selection (admin catalog
  3.44): `when_selected` gives the variant it takes while that table has a
  selected row, on the wire `whenSelected: {selection, variant}`; `variant`
  stays the one without. An action waiting for its `selection` can be
  hidden rather than disabled (`until_selected :hidden`, `untilSelected:
  "hidden"`). Since the separator is drawn only when both kinds are there,
  a bar whose secondary way on becomes secondary once a row is picked
  shows "or" only then.

  A way on that refuses, removes or stops declares `tone :danger` (admin
  catalog 3.59, `tone: "danger"` on the wire) beside its variant; one that
  `run`s a row action takes the tone that action declares.

  A navigation carries `href`, `pagePath` (`/page/<key>`, replacing `href`
  when the host page gives a value) and `live`, or `hrefPath`, the key of
  the selected row holding its address: the rows of that table carry
  `_step_<action>`, the `href_field`'s value (`row_data/3`). An action
  carries `action`, the envelope it sends. The basic catalog draws none.
  """

  alias AshA2ui.Label
  alias AshA2ui.StepBar.Action

  defstruct [
    :previous,
    :separator,
    label: "Step actions",
    actions: [],
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          previous: AshA2ui.StepBar.Previous.t() | nil,
          separator: String.t() | nil,
          label: String.t(),
          actions: [AshA2ui.StepBar.Action.t()]
        }

  @component_id "step_bar"

  @doc "The id of the `stepBar` component."
  @spec component_id() :: String.t()
  def component_id, do: @component_id

  @doc "Where the client keeps the selected row of the table keyed `key`."
  @spec selected_path(atom | String.t()) :: String.t()
  def selected_path(key), do: "/ui/selected/#{key}"

  @doc "The `href_field`s the bar's actions read from the selected row of the table keyed `table`."
  @spec href_fields(t() | nil, atom) :: [atom]
  def href_fields(nil, _table), do: []

  def href_fields(%__MODULE__{actions: actions}, table) do
    for %{selection: ^table, href_field: field} <- actions,
        not is_nil(field),
        uniq: true,
        do: field
  end

  @doc """
  The computed row data a serialized record of the table keyed `table`
  carries for the bar: `_step_<action>`, the address an action's
  `href_field` holds on that row (`""` without one).
  """
  @spec row_data(t() | nil, atom, Ash.Resource.record()) :: %{String.t() => String.t()}
  def row_data(nil, _table, _record), do: %{}

  def row_data(%__MODULE__{actions: actions}, table, record) do
    for %{selection: ^table, href_field: field} = action <- actions,
        not is_nil(field),
        into: %{} do
      {row_key(action), text(Map.get(record, field))}
    end
  end

  defp text(nil), do: ""
  defp text(%Ash.NotLoaded{}), do: ""
  defp text(value), do: to_string(value)

  defp row_key(action), do: "_step_#{action.name}"

  @doc "Whether the bar reads a host page value (so `/page` must be on the wire)."
  @spec page?(t() | nil) :: boolean
  def page?(nil), do: false

  def page?(%__MODULE__{previous: previous, actions: actions}) do
    Enum.any?([previous | actions], &match?(%{page: page} when not is_nil(page), &1))
  end

  @doc """
  The `stepBar` component of `bar`, its words translated with `l10n`.
  `envelope` builds a `run` action's envelope from the action (its label
  translated).
  """
  @spec component(t(), AshA2ui.L10n.t(), (AshA2ui.StepBar.Action.t() -> map)) :: map
  def component(%__MODULE__{} = bar, l10n, envelope) do
    %{
      "id" => @component_id,
      "component" => "stepBar",
      "label" => Label.translate(l10n, bar.label),
      "actions" => Enum.map(bar.actions, &action(&1, l10n, envelope))
    }
    |> put("previous", bar.previous && link(bar.previous, l10n))
    |> put("separator", bar.separator && Label.translate(l10n, bar.separator))
  end

  defp action(action, l10n, envelope) do
    selection = action.selection && selected_path(action.selection)
    label = Label.translate(l10n, action.label || Label.humanize(action.name))

    %{"name" => Atom.to_string(action.name), "label" => label}
    |> Map.put("variant", Atom.to_string(action.variant))
    |> put("tone", action.tone && Atom.to_string(action.tone))
    |> put_address(action)
    |> put("selection", selection)
    |> put("hrefPath", action.href_field && row_key(action))
    |> put("action", action.run && envelope.(%{action | label: label}))
    |> put("whenSelected", when_selected(action))
    |> put("untilSelected", until_selected(action))
  end

  defp until_selected(%{selection: selection, until_selected: :hidden})
       when not is_nil(selection),
       do: "hidden"

  defp until_selected(_action), do: nil

  defp when_selected(%{when_selected: nil}), do: nil

  defp when_selected(action) do
    %{
      "selection" => selected_path(Action.variant_selection(action)),
      "variant" => Atom.to_string(Keyword.fetch!(action.when_selected, :variant))
    }
  end

  defp link(link, l10n), do: put_address(%{"label" => Label.translate(l10n, link.label)}, link)

  # A navigation's address, as a breadcrumb step's.
  defp put_address(map, link) do
    map
    |> put("href", link.href)
    |> put("pagePath", link.page && "/page/#{link.page}")
    |> put("live", link.live && Atom.to_string(link.live))
  end

  defp put(map, _key, nil), do: map
  defp put(map, key, value), do: Map.put(map, key, value)
end
