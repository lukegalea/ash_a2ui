defmodule AshA2ui.DocumentPane do
  @moduledoc """
  Document panes: the document a context's record was read from, drawn
  beside the surface's sections with each value boxed on its page (the
  `document_pane` DSL entity, admin catalog 3.4).

      a2ui do
        context :contract do
          resource MyApp.Contract
        end

        component :detail, :details do
          context :contract
          fields [:name, :payment_term]
        end

        document_pane :document do
          context :contract
          source :page_document
        end

        field :payment_term, do: review(:payment_term_review)
      end

  The pane is bound to the `:detail` cards of its `context`. Each field of
  those cards with a `review` whose citation has `boxes` (see
  `AshA2ui.Review`) is a region of the pane: its boxes, in its review state,
  named by its label, with the field's name as the region id. The field's
  page tag links to it (`region_href/2`), so a person clicking it sees the
  pane open there. The optional `regions` source adds regions no field
  cites.

  ## Data model

  The pane's document travels with its context's record, so every path that
  re-sends the record (a context change, a field action) re-sends the pane
  too. The record carries it at `_document_<name>`:

      %{
        "src" => "/contracts/9/file",      # the address the browser fetches
        "fileName" => "contract.pdf",
        "regions" => [
          %{"id" => "payment_term", "page" => 1, "x" => 0.08, "y" => 0.92,
            "width" => 0.07, "height" => 0.015, "state" => "pending",
            "label" => "Payment term"}
        ]
      }

  or `nil` when the record has no document (the switch is not drawn). The
  pane's own state is at `/ui/documents/<name>`: `%{"shown" => boolean,
  "selected" => region id | nil}`. The renderer writes both as a person
  uses the pane and sends them with the `document_pane` and
  `document_region` actions (`AshA2ui.ActionHandler`), so a host sees them
  like any other action. `AshA2ui.LiveRenderer` keeps `shown` in the
  address: `?<url_param>=shown` while open, no parameter while closed (the
  default).

  ## Open by default on some records (`shown_when`)

  A pane with `shown_when :field` (admin catalog 3.94) opens by default on a
  record whose `field` (a boolean of the context's resource) is `true`: a
  record whose document is the point of the page. The address still
  decides when it says so: `?<url_param>=shown` opens the pane and
  `?<url_param>=hidden` closes it, on any record. Without either the record
  decides. The record's document carries its answer as `"shownByDefault"`
  (`%{"src", "fileName", "regions", "shownByDefault"}`), and the pane is
  built open where it is `true` and the address says nothing. Such a pane's
  switch writes both words to the address (`=shown`, `=hidden`), so once a
  person has used it the address decides, and back and forward replay it.

  ## Region states

  `pending` (read automatically, nobody has checked it), `reviewed` (a
  person checked it), `selected` and `reviewed-selected` (the one a person
  went to, the renderer's), `linked` (the region of the field a person is
  on), `empty` (looked for and not found, with a place in the
  document) and `placed` (admin catalog 3.95: a value the application wrote
  into the document, with nothing to review; drawn neutral). A review
  field's region takes `pending`, `reviewed` or `placed` from its review
  state (`missing` is `empty`).
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.L10n
  alias AshA2ui.Label
  alias Spark.Dsl.Extension

  defstruct [
    :name,
    :context,
    :source,
    :regions,
    :label,
    :description,
    :url_param,
    :shown_when,
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          name: atom,
          context: atom,
          source: atom,
          regions: atom | nil,
          label: String.t() | nil,
          description: String.t() | nil,
          url_param: String.t() | nil,
          shown_when: atom | nil
        }

  @typedoc "One region on the wire."
  @type region :: %{String.t() => String.t() | number}

  @states ~w(pending reviewed selected reviewed-selected linked empty placed)

  # The values the address carries while a pane is open, and while one
  # that opens by default (`shown_when`) is closed.
  @shown "shown"
  @hidden "hidden"

  @doc "The region states."
  @spec states() :: [String.t()]
  def states, do: @states

  @doc "The `document_pane` entities of `resource_or_ui_module`, in order."
  @spec panes(module | Spark.Dsl.t()) :: [t()]
  def panes(resource_or_ui_module) do
    if spark_module?(resource_or_ui_module) do
      resource_or_ui_module
      |> Extension.get_entities([:a2ui])
      |> Enum.filter(&is_struct(&1, __MODULE__))
    else
      []
    end
  end

  # A `LiveRenderer` whose `:ui` is no Spark module (a static page) has no
  # panes.
  defp spark_module?(dsl) when is_map(dsl), do: true

  defp spark_module?(module) do
    is_atom(module) and not is_nil(module) and Code.ensure_loaded?(module) and
      function_exported?(module, :spark_dsl_config, 0)
  end

  @doc "The key of the pane's document in its context's record: `_document_<name>`."
  @spec data_key(t() | atom) :: String.t()
  def data_key(%__MODULE__{name: name}), do: data_key(name)
  def data_key(name) when is_atom(name), do: "_document_#{name}"

  @doc "The data-model path of the pane's own state: `/ui/documents/<name>`."
  @spec ui_path(t() | atom) :: String.t()
  def ui_path(%__MODULE__{name: name}), do: ui_path(name)
  def ui_path(name) when is_atom(name), do: "/ui/documents/#{name}"

  @doc "The address parameter that holds the pane open: `url_param`, else its name."
  @spec url_param(t()) :: String.t()
  def url_param(%__MODULE__{url_param: param}) when is_binary(param) and param != "", do: param
  def url_param(%__MODULE__{name: name}), do: Atom.to_string(name)

  @doc """
  The page-tag address of a region of `pane`: `#<url_param>=<region id>`.
  The renderer opens the pane at that region when a person follows it.
  """
  @spec region_href(t(), String.t() | atom) :: String.t()
  def region_href(pane, id),
    do: "#" <> url_param(pane) <> "=" <> URI.encode_www_form(to_string(id))

  @doc """
  Whether the address `params` hold `pane` open (`?<url_param>=shown`).
  Any other value is the default, closed.
  """
  @spec shown?(t(), map) :: boolean
  def shown?(pane, params) when is_map(params), do: Map.get(params, url_param(pane)) == @shown
  def shown?(_pane, _params), do: false

  @doc """
  What the address `params` say of `pane`: `true` for
  `?<url_param>=shown`, `false` for `?<url_param>=hidden`, `nil` for
  anything else (the pane's default: closed, or its record's `shown_when`).
  """
  @spec address(t(), map) :: boolean | nil
  def address(pane, params) when is_map(params) do
    case Map.get(params, url_param(pane)) do
      @shown -> true
      @hidden -> false
      _default -> nil
    end
  end

  def address(_pane, _params), do: nil

  @doc """
  The pane state of `resource_or_ui_module` the address `params` ask for:
  `%{"<name>" => true}` for each pane they hold open and, from catalog
  3.94, `%{"<name>" => false}` for each they close (`=hidden`). A pane the
  address says nothing of is left out: its record decides (`shown_when`),
  else it is closed. Pass it to `AshA2ui.Info.build_surface/2` as
  `:document_state`; the surface then draws each pane as `url_state/3`
  reports it.
  """
  @spec url_state(module | Spark.Dsl.t(), map) :: %{String.t() => boolean}
  def url_state(resource_or_ui_module, params) do
    for pane <- panes(resource_or_ui_module),
        word <- [address(pane, params)],
        is_boolean(word),
        into: %{} do
      {Atom.to_string(pane.name), word}
    end
  end

  @doc """
  The panes of `resource_or_ui_module` drawn open for the address `params`
  and the context records `records` (`%{context => record}`, each the
  record as read or as the wire carries it): `%{"<name>" => true}` for
  each. The address decides where it says `shown` or `hidden`; otherwise a
  pane with `shown_when` is open when its record's field is `true`
  (`shown_by_default?/2`). The page around a surface follows the drawn
  pane with this one.
  """
  @spec url_state(module | Spark.Dsl.t(), map, map) :: %{String.t() => true}
  def url_state(resource_or_ui_module, params, records) when is_map(records) do
    for pane <- panes(resource_or_ui_module),
        drawn?(address(pane, params), pane, record(records, pane.context)),
        into: %{} do
      {Atom.to_string(pane.name), true}
    end
  end

  defp drawn?(nil, pane, record), do: shown_by_default?(pane, record)
  defp drawn?(word, _pane, _record), do: word == true

  defp record(records, context),
    do: Map.get(records, context, Map.get(records, Atom.to_string(context)))

  @doc """
  Whether `pane` opens by default on `record`: it declares `shown_when`
  and the record's field is `true`. `record` is the record as read (the
  field by name) or as the wire carries it (its document's
  `"shownByDefault"`). Always `false` without `shown_when`.
  """
  @spec shown_by_default?(t(), map | nil) :: boolean
  def shown_by_default?(%__MODULE__{shown_when: nil}, _record), do: false

  def shown_by_default?(%__MODULE__{shown_when: field} = pane, record) when is_map(record) do
    case Map.get(record, data_key(pane)) do
      %{"shownByDefault" => shown} -> shown == true
      _not_on_the_wire -> get(record, field) == true
    end
  end

  def shown_by_default?(_pane, _record), do: false

  @doc """
  The address parameters of `params` with `pane` open or closed: open adds
  `<url_param>=shown`, closed removes the parameter (closed is the
  default, so it leaves nothing behind). A pane with `shown_when` opens by
  default on some records, so closing it writes `<url_param>=hidden`: the
  address decides once a person has used the switch.
  """
  @spec put_param(map, t(), boolean) :: map
  def put_param(params, pane, true), do: Map.put(params, url_param(pane), @shown)

  def put_param(params, %__MODULE__{shown_when: field} = pane, false) when not is_nil(field),
    do: Map.put(params, url_param(pane), @hidden)

  def put_param(params, pane, false), do: Map.delete(params, url_param(pane))

  @doc "The switch's label: `label`, else \"Show document\", translated."
  @spec label(t(), L10n.t()) :: String.t()
  def label(%__MODULE__{label: label}, l10n) when is_binary(label) and label != "",
    do: Label.translate(l10n, label)

  def label(_pane, l10n), do: L10n.t(l10n, msg("Show document"))

  @doc "The words beside the switch, translated, or `nil`."
  @spec description(t(), L10n.t()) :: String.t() | nil
  def description(%__MODULE__{description: text}, l10n) when is_binary(text) and text != "",
    do: Label.translate(l10n, text)

  def description(_pane, _l10n), do: nil

  @doc """
  The viewer's own words, translated with `l10n`. `pageOf` and `pageLabel`
  keep their `%{page}` and `%{count}` placeholders for the renderer.
  """
  @spec strings(L10n.t()) :: %{String.t() => String.t()}
  def strings(l10n) do
    keep = [page: "%{page}", count: "%{count}"]

    %{
      "loading" => L10n.t(l10n, msg("Opening the document")),
      "failed" => L10n.t(l10n, msg("This document can't be shown here.")),
      "pageOf" => L10n.t(l10n, msg("%{page} of %{count}"), keep),
      "pageLabel" => L10n.t(l10n, msg("Page %{page} of %{count}"), keep),
      "previousPage" => L10n.t(l10n, msg("Previous page")),
      "nextPage" => L10n.t(l10n, msg("Next page")),
      "zoomIn" => L10n.t(l10n, msg("Zoom in")),
      "zoomOut" => L10n.t(l10n, msg("Zoom out")),
      "pending" => L10n.t(l10n, msg("Not reviewed")),
      "reviewed" => L10n.t(l10n, msg("Reviewed")),
      "empty" => L10n.t(l10n, msg("Not found in the document")),
      "placed" => L10n.t(l10n, msg("Placed in the document"))
    }
  end

  @doc """
  The document data `record` carries for the panes bound to `context`:
  `%{"_document_<name>" => document | nil}` (see the moduledoc). `fields`
  are the context's detail fields; their reviews give the regions.
  """
  @spec data(AshA2ui.ResolvedView.t(), atom, struct(), [atom]) :: %{String.t() => map | nil}
  def data(view, context, record, fields) do
    for pane <- view.document_panes, pane.context == context, into: %{} do
      {data_key(pane), document(pane, view, record, fields)}
    end
  end

  defp document(pane, view, record, fields) do
    case source(Map.get(record, pane.source)) do
      nil ->
        nil

      source ->
        source
        |> Map.put("regions", field_regions(view, record, fields) ++ host_regions(pane, record))
        |> put_shown_by_default(pane, record)
    end
  end

  # Catalog 3.94: a `shown_when` pane's document says whether its record
  # opens it by default. Other panes' documents are unchanged.
  defp put_shown_by_default(document, %{shown_when: nil}, _record), do: document

  defp put_shown_by_default(document, %{shown_when: field}, record),
    do: Map.put(document, "shownByDefault", Map.get(record, field) == true)

  @doc """
  The document a pane's `source` holds, as the wire carries it
  (`%{"src", "fileName"}`), or `nil` without a `url` (or `href`).
  """
  @spec source(term) :: %{String.t() => String.t()} | nil
  def source(value) when is_map(value) and not is_struct(value) do
    case text(get(value, :url)) || text(get(value, :href)) do
      nil -> nil
      url -> %{"src" => url, "fileName" => text(get(value, :name)) || ""}
    end
  end

  def source(_value), do: nil

  # A review field's boxes, each a region named by the field: its review
  # state, its label.
  defp field_regions(view, record, fields) do
    for name <- fields,
        %{review: review_source, label: label} <- [view.fields[name]],
        review_source,
        %{"state" => state, "boxes" => boxes} <-
          [AshA2ui.Review.normalize(Map.get(record, review_source), view.l10n)],
        box <- boxes do
      Map.merge(box, %{
        "id" => Atom.to_string(name),
        "state" => review_region_state(state),
        "label" => label
      })
    end
  end

  defp review_region_state("missing"), do: "empty"
  defp review_region_state(state), do: state

  defp host_regions(%{regions: nil}, _record), do: []

  defp host_regions(%{regions: source}, record) do
    case Map.get(record, source) do
      list when is_list(list) -> list |> Enum.map(&region/1) |> Enum.reject(&is_nil/1)
      _none -> []
    end
  end

  @doc """
  A region as the wire carries it, or `nil` when it is not one: an `id`
  (text or atom), a box (`AshA2ui.Review.box/1`), a `state` among
  `states/0` (`reviewed_selected` is accepted for `reviewed-selected`;
  missing means `pending`) and an optional text `label`.
  """
  @spec region(term) :: region | nil
  def region(value) when is_map(value) and not is_struct(value) do
    with id when is_binary(id) <- id(get(value, :id)),
         %{} = box <- AshA2ui.Review.box(value),
         state when is_binary(state) <- state(get(value, :state)) do
      box
      |> Map.merge(%{"id" => id, "state" => state})
      |> put_present("label", text(get(value, :label)))
    else
      _not_a_region -> nil
    end
  end

  def region(_value), do: nil

  defp id(id) when is_binary(id) and id != "", do: id
  defp id(id) when is_atom(id) and not is_nil(id) and not is_boolean(id), do: Atom.to_string(id)
  defp id(_id), do: nil

  defp state(nil), do: "pending"
  defp state(state) when is_atom(state), do: state |> Atom.to_string() |> state()

  defp state(state) when is_binary(state) do
    state = String.replace(state, "_", "-")
    if state in @states, do: state
  end

  defp state(_state), do: nil

  @doc """
  The initial `/ui/documents` state of `view`'s panes: `%{"<name>" =>
  %{"shown" => boolean, "selected" => nil}}`, open where `document_state`
  (`url_state/2`'s shape) says so. A pane it says nothing of is open when
  its record opens it by default (`shown_by_default?/2`): `detail` is the
  `/detail` data the surface carries, by context.
  """
  @spec ui_state(AshA2ui.ResolvedView.t(), map, map) :: %{String.t() => map}
  def ui_state(view, document_state, detail \\ %{}) do
    document_state = if is_map(document_state), do: document_state, else: %{}
    detail = if is_map(detail), do: detail, else: %{}

    Map.new(view.document_panes, fn pane ->
      name = Atom.to_string(pane.name)
      shown = drawn?(Map.get(document_state, name), pane, record(detail, pane.context))
      {name, %{"shown" => shown, "selected" => nil}}
    end)
  end

  @doc """
  The loads a pane needs on its context's record: its source, its regions
  and its `shown_when`.
  """
  @spec loads(t(), module) :: [atom]
  def loads(pane, resource) do
    for field <- [pane.source, pane.regions, pane.shown_when],
        field,
        calculation_or_aggregate?(resource, field),
        do: field
  end

  defp calculation_or_aggregate?(resource, name) do
    not is_nil(ResourceInfo.calculation(resource, name)) or
      not is_nil(ResourceInfo.aggregate(resource, name))
  end

  defp get(map, key), do: Map.get(map, key, Map.get(map, Atom.to_string(key)))

  defp text(value) when is_binary(value) and value != "", do: value
  defp text(_value), do: nil

  defp put_present(map, _key, nil), do: map
  defp put_present(map, key, value), do: Map.put(map, key, value)
end
