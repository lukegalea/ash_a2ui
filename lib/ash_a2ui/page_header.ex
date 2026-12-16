defmodule AshA2ui.PageHeader do
  @moduledoc """
  Target struct for the `page_header` DSL entity: the page's header drawn by
  the surface (admin catalog 3.5) — a breadcrumb, a small word over the title
  (`eyebrow`), the title, a line of tags and notes, and buttons — read from
  the record selected into `context`.

  The header's fields are read with that record into `/detail/<context>`,
  like a `:detail` card's, so every refresh of the record (a context
  change, a field action, a `page_action`) redraws the header too. Each
  `header_action` that runs an action carries whether it is offered at
  `/detail/<context>/_header_action_<name>`: its `visible` field holds and
  `Ash.can?/3` lets the person run it. See `data/3`.
  """

  alias AshA2ui.PageHeader.{Action, Item}

  defstruct [
    :context,
    :title,
    :eyebrow,
    breadcrumb_label: "Breadcrumb",
    crumbs: [],
    tags: [],
    meta: [],
    actions: [],
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          context: atom,
          title: atom,
          eyebrow: String.t() | nil,
          breadcrumb_label: String.t(),
          crumbs: [AshA2ui.PageHeader.Crumb.t()],
          tags: [Item.t()],
          meta: [Item.t()],
          actions: [Action.t()]
        }

  @doc "The record fields the header reads, in a stable order."
  @spec fields(t() | nil) :: [atom]
  def fields(nil), do: []

  def fields(%__MODULE__{} = header) do
    items =
      Enum.flat_map(header.tags ++ header.meta, fn item ->
        [item.field, item.tone, item.icon_field, item.help_field]
      end)

    actions = Enum.flat_map(header.actions, &[&1.href, &1.visible])

    Enum.uniq(Enum.reject([header.title | items ++ actions], &is_nil/1))
  end

  @doc "Those of `fields/1` that the header reads and does not show: tones, icons, addresses, gates."
  @spec stored_fields(t() | nil) :: [atom]
  def stored_fields(nil), do: []

  def stored_fields(%__MODULE__{} = header) do
    items = Enum.flat_map(header.tags ++ header.meta, &[&1.tone, &1.icon_field])
    actions = Enum.flat_map(header.actions, &[&1.href, &1.visible])
    Enum.uniq(Enum.reject(items ++ actions, &is_nil/1))
  end

  @doc """
  The header's computed data for `record`: `_header_action_<name>`, for
  each `header_action` that runs an action, whether it is offered to the
  person (`offered?/3`). Merged into `/detail/<context>`.
  """
  @spec data(t() | nil, struct(), keyword) :: %{String.t() => boolean}
  def data(nil, _record, _opts), do: %{}

  def data(%__MODULE__{actions: actions}, record, opts) do
    for %Action{run: run} = action <- actions, run, into: %{} do
      {"_header_action_#{action.name}", offered?(action, record, opts)}
    end
  end

  @doc """
  Whether a header action that runs an Ash action is offered on `record`:
  its `visible` field (when declared) is `true`, and `Ash.can?/3` says the
  actor may run it on that record (`maybe_is: false`: a check that cannot
  decide is a no).
  """
  @spec offered?(Action.t(), struct(), keyword) :: boolean
  def offered?(%Action{run: run} = action, %resource{} = record, opts) do
    visible?(action, record) and
      Ash.can?(
        subject(record, run),
        opts[:actor],
        Keyword.merge([tenant: opts[:tenant], maybe_is: false], in_world(opts, resource, run))
      ) == true
  rescue
    # What the action must carry in this world is not known: it cannot run.
    AshA2ui.World.Refused -> false
  end

  # A generic action is asked about with the record's id, as it is run (`record_id/1`), so a
  # policy that reads the argument decides on the record the act names.
  defp subject(%resource{} = record, run) do
    case Ash.Resource.Info.action(resource, run) do
      %{type: :action} -> {record, run, %{record_id: record_id(record)}}
      _update -> {record, run}
    end
  end

  @doc """
  Whether a generic action takes a record's id, as `record_id`: the generic
  action an act runs (`run`) must, as it is run on the act's record.
  """
  @spec takes_record_id?(Ash.Resource.Actions.Action.t()) :: boolean
  def takes_record_id?(%{arguments: arguments}),
    do: Enum.any?(arguments, &(&1.name == :record_id))

  @doc """
  The id of `record` as an act sends it (`recordId`, the `id` the detail of
  its context holds), which a generic action receives as `record_id`.
  """
  @spec record_id(struct()) :: String.t()
  def record_id(record), do: record |> Map.get(:id) |> to_string()

  defp in_world(opts, resource, run) do
    if AshA2ui.World.of(opts),
      do: opts |> AshA2ui.World.action_opts(resource, run) |> Keyword.take([:tenant, :context]),
      else: []
  end

  defp visible?(%Action{visible: nil}, _record), do: true
  defp visible?(%Action{visible: field}, record), do: Map.get(record, field) == true

  @doc """
  The action named `name` (a string from the client) of a header, or of the
  `AshA2ui.PinnedActs` of a page, that runs an action.
  """
  @spec runnable(t() | AshA2ui.PinnedActs.t() | nil, String.t()) :: Action.t() | nil
  def runnable(nil, _name), do: nil

  def runnable(%{actions: actions}, name) when is_binary(name) do
    Enum.find(actions, &(&1.run && Atom.to_string(&1.name) == name))
  end

  def runnable(_header, _name), do: nil

  @doc """
  The `action` entity whose `prompt_fields` the button `action` of `header` (a
  page header or the `AshA2ui.PinnedActs` of a page) asks for before it runs
  (admin catalog 3.86), or `nil`. A prompt's inputs are those of the surface's
  resource, so only an act on a context of that resource asks: any other runs
  with no input, as before.
  """
  @spec prompt(AshA2ui.ResolvedView.t(), t() | AshA2ui.PinnedActs.t(), Action.t()) ::
          AshA2ui.Action.t() | nil
  def prompt(view, %{context: context}, %Action{run: run}) when not is_nil(run) do
    with %{resource: resource} <- view.contexts[context],
         true <- resource == view.resource,
         %AshA2ui.Action{prompt_fields: [_ | _]} = setting <- Map.get(view.actions, run) do
      setting
    else
      _none -> nil
    end
  end

  def prompt(_view, _header, _action), do: nil
end
