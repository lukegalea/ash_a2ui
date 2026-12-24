defmodule AshA2ui.Dynamic do
  @moduledoc """
  Agent-composed surfaces: build and serve A2UI surfaces from a runtime,
  JSON-serializable **surface spec** — typically emitted by an LLM as
  structured tool output — with the same validation rigor as the compile-time
  `a2ui` DSL.

  A spec is *not* raw A2UI. It is a declarative mirror of the DSL vocabulary
  (components, fields, queries, presets, groups, row layouts, nested forms,
  actions, contexts, related tables, reference links, calendar tables,
  layouts, and the components that read a source) that references
  resources, attributes, actions and sources **by name**; the server resolves,
  validates, and encodes everything. The spec composer never controls the
  wire payload, only the same knobs a DSL author has.

  ## Pipeline

      spec (JSON map)
        │  AshA2ui.Dynamic.resolve(spec, allowlist: [...])
        ├─ bounds on its depth, its values and its bytes
        ├─ a spec that names a recipe is replaced by the one the recipe makes
        │    (the same bounds hold for it)
        ├─ resource looked up in the host-configured allowlist
        ├─ entities built through Spark's own entity schemas
        │    (AshA2ui.Dynamic.Parser — same option types/defaults as the DSL)
        ├─ field inference (AshA2ui.Transformers.InferFields)
        ├─ THE compile-time verifiers, run at runtime over a synthetic
        │    standalone-style DSL state (VerifyComponents/Layouts/Contexts/
        │    Fields/Actions/Queries/Calendar/Relationships/NestedForms — the
        │    same modules, the same messages)
        └─ {:ok, %AshA2ui.Dynamic.Surface{}} | {:error, [%Dynamic.Error{}]}

  The returned surface then flows through the exact machinery declared
  surfaces use:

    * `build_surface/2` → `AshA2ui.Info.build_surface/2` → the versioned
      encoder (authorized reads, query allowlists, context scoping),
    * `handle_action/3` → `AshA2ui.ActionHandler.handle/3` (row-action
      allowlist, `visible_when` enforcement, actor-based authorization with
      `authorize?: true` by default).

  ## The allowlist

  Dynamic surfaces may only render resources the host explicitly offers:

      allowlist = AshA2ui.Dynamic.allowlist([MyApp.Feedback, MyApp.User])

  `allowlist/1` names each resource by its short module name
  (`"Feedback"`); pass a `%{"name" => Module}` map to control naming. The
  allowlist gates the surface's own resource, every `context` resource,
  every related table's `resource` and every `sections` source.
  Relationship traversal (selects, `source` columns, search paths) is
  bounded the same way it is for declared surfaces: only the resource's own
  public relationships are walkable, and every read is authorized against
  the actor.

  `extension_resources/1` collects every resource of an OTP app's Ash
  domains that carries the `AshA2ui` extension — a convenient default
  allowlist ("what already has a declared surface may also be composed").

  ## Sources

  A chart, report, tree, graph, diff, log tail, tape or receipt reads something
  of the host. The host offers it under a name (`:sources`), and a spec gives
  the name, which is compared as text:

      sources = %{
        "lineage" => MyApp.Jobs.GraphSource,
        "cash" => {MyApp.Account, :balance_by_week, fields: [:week, :balance]},
        "forecast" =>
          {MyApp.Account, :projected_balance, fields: [:week, :balance], simulated: true}
      }

  A module serves the kinds whose `Source` behaviour it implements. `{resource,
  action, opts}` serves charts and reports on a surface over that resource:

    * `:fields` (required) — the keys of the action's rows that a spec may show.
      The action's public arguments are those a spec may ask the reader for.
    * `:simulated`, `:synthetic` — what the rows are, as on a declared chart, which
      carries the label. Such rows are offered to charts only. A spec has no key
      for either, nor for `action` or `world`.

  A source that is offered wrongly raises: it is the host's mistake.

  ## The word on an action

  That an action asks first, is drawn in red, shows what it will do, scopes the options
  of its prompt or runs code of the host is the host's statement, so a spec has no key
  for `confirm`, `tone`, `effects` or `prompt_options`. With `actions_from:` the host names
  the declared surface that says it (`AshA2ui.Dynamic.HostActions`):

      AshA2ui.Dynamic.resolve(spec, allowlist: allowlist, actions_from: MyApp.CustomerUI)

  ## Recipes

  A host can offer arrangements under a name (`AshA2ui.Dynamic.Recipe`):

      config :ash_a2ui, :recipes, [AshA2ui.Dynamic.Recipes.Review]

  A spec then names one and says what goes in it (`{"recipe": "review", "bindings": {...}}`).
  `resolve/2` has the recipe write the spec, and resolves that one. The surface holds it.

  ## Serving surfaces safely (the host contract)

  `resolve/2` is stateless; making the round trip tamper-proof is a
  **storage discipline** (see `AshA2ui.Dynamic.Surface`):

    1. resolve once, server-side; keep the `%Surface{}` in server state
       (LiveView assign, ETS, cache) keyed by `surface.surface_id`,
    2. serve client `action` envelopes with `handle_action/3` on the
       **server-held** struct — never rebuild a surface from anything the
       client echoes back,
    3. drop the struct when the surface is dismissed.

  Specs never contain secrets and validation is deterministic, so storing
  and re-resolving the raw spec (e.g. after a LiveView reconnect) is also
  sound — the important invariant is that the *server* is the only source
  of the spec.

  ## LLM integration

  Pass `locale:` to `spec_schema/2` so the agent writes the spec's text in the
  user's language. That text is shown as written (it is in no catalog); chrome
  and humanized labels are still translated. `AshA2ui.Dynamic.Error` messages
  stay English: they are for agents and developers, not readers.

  `spec_schema/1` returns a JSON Schema for the spec, ready to hand to an
  LLM as a tool parameter schema. `describe_resources/1` returns a compact
  JSON-able description of each allowlisted resource (fields, actions,
  relationships) for the tool description or system prompt — an LLM cannot
  compose against fields it cannot see. Validation errors are structured
  and reuse the compile-time verifier messages (which enumerate what *is*
  available), so a tool loop can feed them back for self-correction:

      case AshA2ui.Dynamic.resolve(spec, allowlist: allowlist) do
        {:ok, surface} -> render(surface)
        {:error, errors} -> {:error, AshA2ui.Dynamic.Error.messages(errors)}
      end
  """

  alias AshA2ui.Dynamic.Bounds
  alias AshA2ui.Dynamic.Diff
  alias AshA2ui.Dynamic.Error
  alias AshA2ui.Dynamic.HostActions
  alias AshA2ui.Dynamic.Parser
  alias AshA2ui.Dynamic.Promoter
  alias AshA2ui.Dynamic.Recipes
  alias AshA2ui.Dynamic.Serializer
  alias AshA2ui.Dynamic.Sources
  alias AshA2ui.Dynamic.Surface
  alias AshA2ui.Transformers.InferFields
  alias Spark.Dsl.Extension

  @resolve_opts [
    :allowlist,
    :surface_id,
    :sources,
    :via_allowlist,
    :actions_from,
    :crumbs,
    :imported?
  ]

  # The cell cap of a composed board; see max_composed_cells/0.
  @max_composed_cells 12

  @doc """
  Resolves and validates a surface `spec` (a JSON-decoded, string-keyed map)
  into an `AshA2ui.Dynamic.Surface`.

  ## Options

    * `:allowlist` (required) — the resources the spec may render, as
      returned by `allowlist/1` (or any `%{"name" => Module}` map).
    * `:surface_id` — the A2UI surface id. Defaults to a generated
      `"dyn_<resource>_<hex>"` id, unique per resolve, so a newly composed
      surface always replaces a previous one client-side.
    * `:via_allowlist` — the modules a spec's `via`-delegated row actions
      may dispatch to (default: none — a spec carrying `via` is rejected
      unless the host passes this). Via delegates run host code, so — unlike
      declared surfaces, where the delegate is reviewed source — the set of
      callable modules is host configuration, with the same discipline as
      `:allowlist`. A spec's module is looked up among them by name, and its
      function among those the module exports at the applied arity.
    * `:sources` — what the `"source"` of a chart, report, tree, graph,
      diff, log tail, tape or receipt may name (default: none, so a spec with
      one of them is refused). See "Sources" in the module documentation.
    * `:actions_from` — the declared surface that has the word on the actions a
      spec offers: a module with an `a2ui` section, or several. What its
      `action` entities say (`confirm`, `tone`, `effects`, `prompt_options`,
      `via`, the label and the rest) holds here as it does there, and an
      action that it does not offer is refused. See
      `AshA2ui.Dynamic.HostActions`. Without it (the default) an action has
      what its spec says, which has no word for these, and a `page_header`
      has no buttons: one with `actions` is refused.
    * `:crumbs` — the breadcrumb of the spec's `page_header`, which are the host's
      addresses and so never the spec's: a list of maps (or keyword lists) with a
      `:label` and any of `:href`, `:page` and `:live`, as the DSL's `crumb` takes them.
      The label is the host's word, translated in the metadata domain as a declared
      surface's is. A spec without a `page_header` takes none. They are not part of the
      spec: `to_dsl_source/2` leaves them out, and a promoted surface declares its own.
      A crumb of another shape raises an `ArgumentError`.
    * `:imported?` — `true` for a spec produced by
      `AshA2ui.Dynamic.Importer.import/1`. Its labels are the declared
      surface's own, which the host's catalog translates, so none is shown
      as written (default `false`: the spec's text is its author's, shown
      as written, see `build_surface/2`).

  Returns `{:ok, surface}` or `{:error, [%AshA2ui.Dynamic.Error{}]}`.
  """
  @spec resolve(map, keyword) :: {:ok, Surface.t()} | {:error, [Error.t()]}
  def resolve(spec, opts) do
    Keyword.validate!(opts, @resolve_opts)
    allowlist = Keyword.fetch!(opts, :allowlist)

    with {:ok, spec, recipe} <- expand(spec) do
      case resolve_expanded(spec, allowlist, opts) do
        {:ok, surface} -> {:ok, %{surface | recipe: recipe}}
        {:error, errors} -> {:error, Recipes.within(errors, recipe)}
      end
    end
  end

  defp expand(spec) do
    with :ok <- Bounds.check(spec), do: Recipes.expand(spec)
  end

  defp resolve_expanded(spec, allowlist, opts) do
    with {:ok, resource} <- spec_resource(spec, allowlist),
         {:ok, title} <- spec_title(spec),
         {:ok, entities} <-
           Parser.parse(Map.drop(spec, ["resource", "title"]), allowlist,
             resource: resource,
             sources: opts[:sources],
             via_allowlist: opts[:via_allowlist]
           ),
         :ok <- require_component(entities),
         :ok <- header_actions_need_host(entities, opts[:actions_from]),
         {:ok, entities} <- HostActions.apply(entities, resource, opts[:actions_from]),
         entities = with_crumbs(entities, opts[:crumbs]),
         surface_id =
           Keyword.get_lazy(opts, :surface_id, fn -> generate_surface_id(resource) end),
         {:ok, dsl_state} <-
           infer_fields(synthetic_dsl_state(resource, surface_id, entities)),
         :ok <- run_verifiers(dsl_state),
         :ok <- validate_composed_sections(dsl_state, resource) do
      {:ok,
       %Surface{
         surface_id: surface_id,
         resource: resource,
         title: title,
         spec: spec,
         dsl_state: dsl_state,
         actions_from: opts[:actions_from],
         imported?: Keyword.get(opts, :imported?, false)
       }}
    end
  end

  @doc """
  Builds the surface's A2UI messages through `AshA2ui.Info.build_surface/2`:
  one inline `createSurface` message.

  Takes the same options (`:actor`, `:tenant`, `:authorize?`, `:domain`,
  `:query_state`, `:context_state`, and the localization options of
  `AshA2ui.L10n`); reads are authorized by default.

  The text the spec's author wrote (titles, labels, `prompt_title`, and the
  `labels`, `icon_labels`, `swimlane_labels`, `detail_text`, `badge_text` and
  `badge_help` maps) is shown as written, not translated. It is matched by its string, so
  another label with exactly the same text is shown as written too. A spec
  resolved with `imported?: true` has no such text.
  """
  @spec build_surface(Surface.t(), keyword) :: [map]
  def build_surface(%Surface{} = surface, opts \\ []) do
    AshA2ui.Info.build_surface(surface.dsl_state, surface_opts(surface, opts))
  end

  @doc """
  Builds a data-only refresh (`updateDataModel`) through
  `AshA2ui.Info.build_data_model/2`. Same options as `build_surface/2`.

  Pushed as it is, it starts the surface again and closes what a person has
  open. `AshA2ui.Refresh.messages/4` makes of it a refresh that does not.
  """
  @spec build_data_model(Surface.t(), keyword) :: map
  def build_data_model(%Surface{} = surface, opts \\ []) do
    AshA2ui.Info.build_data_model(surface.dsl_state, surface_opts(surface, opts))
  end

  @doc """
  Handles a client `action` envelope for a **server-held** surface through
  `AshA2ui.ActionHandler.handle/3` — the row-action allowlist, query
  allowlists, `visible_when` enforcement, and actor-based authorization
  apply exactly as on declared surfaces.

  Takes the same options as `AshA2ui.ActionHandler.handle/3` (`:actor`,
  `:tenant`, `:authorize?`).
  """
  @spec handle_action(Surface.t(), map, keyword) :: {:ok, [map]} | {:error, [map]}
  def handle_action(%Surface{} = surface, action_message, opts \\ []) do
    AshA2ui.ActionHandler.handle(surface.dsl_state, action_message, surface_opts(surface, opts))
  end

  @doc false
  # The text the spec's author wrote is not in any catalog: the translators
  # return it as written, and still translate every other label and string.
  # A spec imported from a declared surface carries the host's own labels,
  # which its catalog holds: nothing in it is verbatim.
  def surface_opts(%Surface{imported?: true}, opts), do: opts

  def surface_opts(%Surface{spec: spec}, opts),
    do: Keyword.put(opts, :verbatim, MapSet.new(authored_text(spec)))

  # The options whose value is words for a reader, and the maps that hold such words.
  @texts [
    "title",
    "label",
    "prompt_title",
    "section",
    "heading",
    "eyebrow",
    "help",
    "help_label",
    "description",
    "expand_label",
    "note",
    "empty_text"
  ]
  @text_maps [
    "labels",
    "param_placeholders",
    "icon_labels",
    "swimlane_labels",
    "detail_text",
    "badge_text",
    "badge_help"
  ]

  defp authored_text(%{} = node) do
    Enum.flat_map(node, fn
      {key, value} when key in @texts and is_binary(value) -> [value]
      {key, %{} = map} when key in @text_maps -> map |> Map.values() |> Enum.filter(&is_binary/1)
      {_key, value} -> authored_text(value)
    end)
  end

  defp authored_text(list) when is_list(list), do: Enum.flat_map(list, &authored_text/1)
  defp authored_text(_leaf), do: []

  # --- the spec-as-artifact lifecycle ---------------------------------------------

  @doc """
  Serializes a spec (or a resolved surface's spec) to its **canonical**
  versioned JSON form: object keys sorted at every level, array order
  preserved, wrapped in a `{"spec": ..., "spec_format": #{Serializer.spec_format()}}`
  envelope (see `AshA2ui.Dynamic.Serializer`).

  Canonical serialization is deterministic — semantically identical specs
  serialize byte-identically — which makes stored specs diffable,
  fingerprintable, and stable under version control.
  """
  @spec serialize(map | Surface.t()) :: String.t()
  def serialize(%Surface{spec: spec}), do: Serializer.serialize(spec)
  def serialize(spec) when is_map(spec), do: Serializer.serialize(spec)

  @doc """
  A stable content fingerprint (`"sha256:<hex>"` of the canonical
  serialization) of a spec or resolved surface — the identity stored specs
  and promoted modules are traced by. Input key order never matters.
  """
  @spec fingerprint(map | Surface.t()) :: String.t()
  def fingerprint(%Surface{spec: spec}), do: Serializer.fingerprint(spec)
  def fingerprint(spec) when is_map(spec), do: Serializer.fingerprint(spec)

  @doc """
  Loads a serialized spec (as produced by `serialize/1`) back into a served
  surface, **re-validating it against the current resource state** through
  `resolve/2` (same options).

  A stored spec is a claim about resources that may have changed since it
  was saved. Deserialization therefore never trusts it: fields, actions, or
  resources removed in the meantime surface as the same structured
  `AshA2ui.Dynamic.Error` list a freshly composed spec would produce —
  drift becomes reviewable errors, not a crash. Malformed payloads and
  unknown `spec_format` versions are reported the same way.
  """
  @spec deserialize(String.t(), keyword) :: {:ok, Surface.t()} | {:error, [Error.t()]}
  def deserialize(serialized, opts) when is_binary(serialized) do
    with {:ok, spec} <- Serializer.deserialize(serialized) do
      resolve(spec, opts)
    end
  end

  @doc """
  The human-reviewable change summary between two specs — what a ratifying
  human reads. Accepts spec maps, serialized specs, and `%Surface{}` structs
  interchangeably. A spec that names a recipe is compared as what the recipe
  makes of it, and raises an `ArgumentError` when it makes nothing.

  The diff is computed at the spec vocabulary level (components, queries and
  their presets, fields, actions, contexts, matched by name; option changes
  with old and new values), never as a raw JSON diff. See
  `AshA2ui.Dynamic.Diff` for the change structure and
  `AshA2ui.Dynamic.Diff.summary/1` for the rendered lines.
  """
  @spec diff(map | String.t() | Surface.t(), map | String.t() | Surface.t()) :: Diff.t()
  def diff(old, new) do
    Diff.compute(expanded!(old), expanded!(new))
  end

  defp expanded!(given) do
    case given |> to_spec!() |> expand() do
      {:ok, spec, _recipe} -> spec
      {:error, errors} -> raise ArgumentError, Enum.join(Error.messages(errors), "; ")
    end
  end

  @doc """
  Promotes a validated spec into the source of a checked-in standalone UI
  module — a formatted, compile-ready `use AshA2ui.Standalone` module with
  the equivalent `a2ui do ... end` block and a provenance comment carrying
  the spec's `fingerprint/1`.

  The spec is validated through `resolve/2` first; promotion of an invalid
  (or drifted) spec returns its errors. Resolving the generated module
  produces a surface equivalent to resolving the spec directly. Of a spec that
  names a recipe, the source is the whole declaration, under the comment
  `# recipe: <name>@<fingerprint of the request>`.

  ## Options

    * `:module` (required) — the module name to generate.
    * `:allowlist` (required) — as `resolve/2`; also maps the spec's
      resource names back to modules in the generated source.
    * `:surface_id` — the surface id declared in the generated block.
      Defaults to the underscored last segment of `:module` (a promoted
      surface should have a stable id, not a per-resolve `dyn_` one).
    * `:via_allowlist`, `:sources` — as `resolve/2`; required for specs whose
      actions declare `via`, or whose components have a source, since promotion
      re-resolves the spec first.
    * `:actions_from` — as `resolve/2`; the generated `action` blocks say what
      that surface says. Of a `%Surface{}` that was resolved with one, it is
      that one.
  """
  @spec to_dsl_source(map | Surface.t(), keyword) :: {:ok, String.t()} | {:error, [Error.t()]}
  def to_dsl_source(spec_or_surface, opts) do
    Keyword.validate!(opts, [
      :module,
      :allowlist,
      :surface_id,
      :sources,
      :via_allowlist,
      :actions_from
    ])

    module = Keyword.fetch!(opts, :module)
    allowlist = Keyword.fetch!(opts, :allowlist)
    spec = to_spec!(spec_or_surface)

    resolve_opts =
      opts
      |> Keyword.take([:allowlist, :sources, :via_allowlist])
      |> Keyword.put(:surface_id, "promotion_check")
      |> Keyword.put(:actions_from, opts[:actions_from] || actions_from(spec_or_surface))

    with {:ok, surface} <- resolve(spec, resolve_opts) do
      {:ok,
       Promoter.generate(
         surface.spec,
         module,
         surface.resource,
         allowlist,
         [recipe: recipe_of(spec_or_surface) || surface.recipe, said: HostActions.said(surface)] ++
           Keyword.take(opts, [:surface_id, :sources])
       )}
    end
  end

  # A surface holds the spec that its recipe made, which names none.
  defp recipe_of(%Surface{recipe: recipe}), do: recipe
  defp recipe_of(_spec), do: nil

  defp actions_from(%Surface{actions_from: from}), do: from
  defp actions_from(_spec), do: nil

  defp to_spec!(%Surface{spec: spec}), do: spec
  defp to_spec!(spec) when is_map(spec), do: spec

  defp to_spec!(serialized) when is_binary(serialized) do
    case Serializer.deserialize(serialized) do
      {:ok, spec} ->
        spec

      {:error, errors} ->
        raise ArgumentError,
              "not a serialized surface spec: #{Enum.join(Error.messages(errors), "; ")}"
    end
  end

  # --- allowlist ----------------------------------------------------------------

  @doc """
  Normalizes an allowlist: a list of Ash resource modules (named by their
  short module name) or a `%{"name" => Module}` map (names must match the
  spec name format). Raises on non-resources and name collisions —
  the allowlist is host configuration, not client input.
  """
  @spec allowlist([module] | %{String.t() => module}) :: %{String.t() => module}
  def allowlist(resources) when is_list(resources) do
    resources
    |> Map.new(fn resource -> {short_name(resource), resource} end)
    |> tap(fn named ->
      if map_size(named) != length(Enum.uniq(resources)) do
        raise ArgumentError,
              "resource short names collide in #{inspect(resources)} — " <>
                "pass a %{\"name\" => Module} map to disambiguate"
      end
    end)
    |> allowlist()
  end

  def allowlist(named) when is_map(named) do
    Enum.each(named, fn {name, resource} ->
      unless is_binary(name) and name =~ ~r/\A[a-zA-Z][a-zA-Z0-9_]*\z/ do
        raise ArgumentError, "allowlist name #{inspect(name)} must match ^[a-zA-Z]\\w*$"
      end

      unless Ash.Resource.Info.resource?(resource) do
        raise ArgumentError, "#{inspect(resource)} is not an Ash resource"
      end
    end)

    named
  end

  @doc """
  Every resource of `otp_app`'s configured Ash domains that carries the
  `AshA2ui` extension — a convenient default allowlist: what already has a
  declared surface may also be composed dynamically.
  """
  @spec extension_resources(atom) :: [module]
  def extension_resources(otp_app) do
    otp_app
    |> Application.get_env(:ash_domains, [])
    |> Enum.flat_map(&Ash.Domain.Info.resources/1)
    |> Enum.filter(&(AshA2ui in Spark.extensions(&1)))
    |> Enum.uniq()
  end

  # --- LLM-facing descriptions -----------------------------------------------------

  @doc """
  A compact, JSON-able description of every allowlisted resource — the
  vocabulary an LLM needs to compose valid specs: public attributes
  (name/type/enum values), public calculations and aggregates, actions
  (type, accepts, arguments), and public relationships. Embed it in the
  tool description or system prompt alongside `spec_schema/1`.
  """
  @spec describe_resources(%{String.t() => module}) :: [map]
  def describe_resources(allowlist) do
    allowlist
    |> Enum.sort_by(fn {name, _resource} -> name end)
    |> Enum.map(fn {name, resource} -> describe_resource(name, resource) end)
  end

  defp describe_resource(name, resource) do
    %{
      "resource" => name,
      "attributes" => Enum.map(Ash.Resource.Info.public_attributes(resource), &describe_field/1),
      "calculations" =>
        Enum.map(Ash.Resource.Info.public_calculations(resource), &describe_field/1),
      "aggregates" =>
        Enum.map(Ash.Resource.Info.public_aggregates(resource), &%{"name" => to_string(&1.name)}),
      "actions" => Enum.map(Ash.Resource.Info.actions(resource), &describe_action/1),
      "relationships" =>
        for relationship <- Ash.Resource.Info.public_relationships(resource) do
          %{
            "name" => to_string(relationship.name),
            "type" => to_string(relationship.type),
            "destination" => short_name(relationship.destination)
          }
        end
    }
  end

  defp describe_field(%{name: name, type: type} = field) do
    base = %{"name" => to_string(name), "type" => type_name(type)}

    case enum_values(field) do
      nil -> base
      values -> Map.put(base, "one_of", Enum.map(values, &to_string/1))
    end
  end

  defp describe_field(%{name: name}), do: %{"name" => to_string(name)}

  defp describe_action(action) do
    base = %{"name" => to_string(action.name), "type" => to_string(action.type)}

    base
    |> put_names("accepts", List.wrap(Map.get(action, :accept)))
    |> put_names("arguments", Enum.map(Map.get(action, :arguments, []), & &1.name))
  end

  defp put_names(map, _key, []), do: map
  defp put_names(map, key, names), do: Map.put(map, key, Enum.map(names, &to_string/1))

  defp enum_values(%{type: Ash.Type.Atom, constraints: constraints}) do
    constraints[:one_of]
  end

  defp enum_values(%{type: type}) do
    if AshA2ui.TypeMapper.enum_type?(Ash.Type.get_type(type)) do
      Ash.Type.get_type(type).values()
    end
  end

  defp type_name(type) do
    type |> Ash.Type.get_type() |> Module.split() |> List.last() |> Macro.underscore()
  rescue
    _not_a_module -> inspect(type)
  end

  # --- spec schema ------------------------------------------------------------------

  @doc """
  The JSON Schema (draft-07-compatible object schema) of the surface spec,
  ready to use as an LLM tool parameter schema. `allowlist` constrains the
  `resource` (and context `resource`) enums to the host's allowlisted names.

  With `sources:`, as `resolve/2` takes it, the schema also has the components
  that read a source, and says what each one offers. Without it they are left
  out, since a spec with one would be refused.

  When the host offers recipes (`AshA2ui.Dynamic.Recipe`), the schema has `recipe` and
  `bindings`, with what each recipe is for. `resource` and `components` are then not required
  by the schema, because a spec that names a recipe has neither. `resolve/2` requires them
  of every other spec.

  With `locale:` (e.g. `"fr"`), the schema description also tells the agent
  to write the spec's text in that language. The agent's text is shown as
  written, in every locale: `build_surface/2`, `build_data_model/2` and
  `handle_action/3` pass it through the translators untouched (the
  surface's `title`, and `label`, `prompt_title`, `labels`, `icon_labels`,
  `swimlane_labels` and `detail_text` values). The labels the spec does not
  write, and the chrome, are translated as on a declared surface.
  """
  @spec spec_schema(%{String.t() => module}) :: map
  def spec_schema(allowlist, opts \\ []) do
    sources = Sources.new!(opts[:sources] || %{})

    allowlist
    |> base_spec_schema(sources)
    |> put_recipes(Recipes.all())
    |> localize_schema(Keyword.get(opts, :locale))
  end

  defp put_recipes(schema, recipes) when recipes == %{}, do: schema

  defp put_recipes(schema, recipes) do
    recipes = recipes |> Map.values() |> Enum.sort_by(& &1.name)

    offered = %{
      "recipe" => %{
        "type" => "string",
        "enum" => Enum.map(recipes, & &1.name),
        "description" =>
          "An arrangement to use instead of writing the surface: give it with `bindings` and " <>
            "nothing else. " <> Enum.map_join(recipes, " ", &"#{&1.name}: #{&1.description}")
      },
      "bindings" => %{
        "type" => "object",
        "description" => "What the recipe is made with, as it describes."
      }
    }

    schema
    |> Map.delete("required")
    |> Map.update!("properties", &Map.merge(&1, offered))
    |> Map.update!(
      "description",
      &(&1 <> " Give `resource` and `components`, or else `recipe` and `bindings`.")
    )
  end

  defp localize_schema(schema, nil), do: schema

  defp localize_schema(schema, locale) do
    Map.update!(schema, "description", &(&1 <> " " <> locale_instruction(locale)))
  end

  @doc """
  The sentence that tells the composing agent which language to write the
  spec's text in. `spec_schema/2` appends it for `locale:`; use it directly
  in a system prompt.

      iex> AshA2ui.Dynamic.locale_instruction("fr")
      "Write every human-readable text (titles, labels, prompts) in the language with locale code \\"fr\\". Keep resource, field and action names and enum values exactly as listed."
  """
  @spec locale_instruction(String.t()) :: String.t()
  def locale_instruction(locale) when is_binary(locale) and locale != "" do
    "Write every human-readable text (titles, labels, prompts) in the language with " <>
      "locale code #{inspect(locale)}. Keep resource, field and action names and enum " <>
      "values exactly as listed."
  end

  # What a spec calls a part of its own. A name it takes from the resource may end in "?".
  @own_name %{"type" => "string", "pattern" => "^[a-zA-Z][a-zA-Z0-9_]*$", "maxLength" => 64}

  defp base_spec_schema(allowlist, sources) do
    resource_names = allowlist |> Map.keys() |> Enum.sort()
    name = %{"type" => "string", "pattern" => "^[a-zA-Z][a-zA-Z0-9_]*\\??$", "maxLength" => 64}
    name_list = %{"type" => "array", "items" => name, "maxItems" => 64}

    %{
      "type" => "object",
      "description" =>
        "A declarative A2UI surface spec: components over ONE resource, referencing " <>
          "its attributes and actions by name. The server validates every reference " <>
          "and builds the actual UI payload. A key that is not listed is refused, and a " <>
          "spec has at most #{Bounds.max_values()} values, #{Bounds.max_bytes()} bytes of " <>
          "text and #{Bounds.max_depth()} levels.",
      "properties" => %{
        "resource" => %{
          "type" => "string",
          "enum" => resource_names,
          "description" => "The resource this surface renders."
        },
        "title" => %{
          "type" => "string",
          "maxLength" => 120,
          "description" => "Human-readable panel title."
        },
        "components" => %{
          "type" => "array",
          "minItems" => 1,
          "maxItems" => 64,
          "items" => component_schema(name, name_list, resource_names, sources),
          "description" =>
            "The surface's components: usually one table (plus optionally one form). " <>
              "Multiple tables/details need distinguishing names."
        },
        "queries" => %{
          "type" => "array",
          "maxItems" => 64,
          "items" => query_schema(name, name_list),
          "description" =>
            "Named search/sort/filter/pagination allowlists referenced by tables via " <>
              "their \"query\". Only declared fields become searchable/sortable/filterable."
        },
        "fields" => %{
          "type" => "array",
          "maxItems" => 64,
          "items" => field_schema(name, name_list),
          "description" => "Optional per-field presentation overrides, shared across components."
        },
        "actions" => %{
          "type" => "array",
          "maxItems" => 64,
          "items" => action_schema(name, name_list),
          "description" =>
            "Optional per-action metadata for row actions or the form's actions: refresh " <>
              "targets, argument prompts, per-row visibility conditions."
        },
        "contexts" => %{
          "type" => "array",
          "maxItems" => 64,
          "items" => context_schema(name, name_list, resource_names),
          "description" =>
            "Named record selections (\"pick a user\") that scope tables " <>
              "(context_filter) and detail components. Advanced; omit unless needed."
        },
        "layout" => layout_schema(name_list),
        "document_pane" => document_pane_schema(name),
        "page_header" => page_header_schema(name)
      },
      "required" => ["resource", "components"],
      "additionalProperties" => false
    }
  end

  defp layout_schema(name_list) do
    %{
      "type" => "object",
      "description" =>
        "Places the surface's components side by side: one or two rows of two or three " <>
          "columns (with two rows, a row may be one column). Not together with a " <>
          "document_pane.",
      "properties" => %{
        "name" => @own_name,
        "columns" => %{
          "type" => "array",
          "minItems" => 2,
          "maxItems" => 6,
          "items" => %{
            "type" => "object",
            "properties" => %{
              "name" => @own_name,
              "label" => text("The column's tab on a narrow screen (default: its name)."),
              "row" => %{"type" => "integer", "minimum" => 1, "maximum" => 2},
              "weight" => %{
                "type" => "integer",
                "minimum" => 1,
                "maximum" => 12,
                "description" => "The column's share of its row's width."
              },
              "min" => %{
                "type" => "integer",
                "minimum" => 0,
                "maximum" => 2000,
                "description" => "The column's least width, in px."
              },
              "expanded" => %{
                "type" => "boolean",
                "description" => "true on exactly one column: the one shown wide by default."
              },
              "collapse" => %{
                "type" => "boolean",
                "description" => "true on a column that hides first when there is no room."
              },
              "components" =>
                Map.put(
                  name_list,
                  "description",
                  "Names of the components in this column, or the kind of an unnamed one. " <>
                    "Any but a form; each in at most one column."
                ),
              "contexts" =>
                Map.put(name_list, "description", "Contexts whose picker is in this column."),
              "preset" => %{
                "type" => "string",
                "enum" => ["retained_inspector"],
                "description" =>
                  "What the column keeps (3.86): retained_inspector keeps its children " <>
                    "mounted and its box reserved while the record it will show is read. " <>
                    "It names exactly one context (\"context\") and cannot collapse."
              },
              "context" => %{
                "type" => "string",
                "description" => "The context a preset column shows."
              }
            },
            "required" => ["name"],
            "additionalProperties" => false
          }
        }
      },
      "required" => ["name", "columns"],
      "additionalProperties" => false
    }
  end

  defp page_header_schema(name) do
    item = %{
      "type" => "object",
      "properties" => %{
        "field" => Map.put(name, "description", "The field whose value is the text."),
        "tone" =>
          Map.put(name, "description", "A field that holds the tone (info, success, warning...)."),
        "icon" => text("Icon name drawn before the text.", 64),
        "icon_field" => Map.put(name, "description", "A field that holds the icon's name."),
        "help" => text("A tooltip."),
        "help_field" => Map.put(name, "description", "A field that holds the tooltip."),
        "help_label" => text("The accessible name of the tooltip's own mark.")
      },
      "required" => ["field"],
      "additionalProperties" => false
    }

    list = &%{"type" => "array", "maxItems" => 64, "items" => &1, "description" => &2}

    %{
      "type" => "object",
      "description" =>
        "The heading of a page about one record, read from the record chosen in a context. " <>
          "It replaces the plain heading with the surface's title.",
      "properties" => %{
        "context" => Map.put(name, "description", "The context whose record the page is of."),
        "title" => Map.put(name, "description", "The field that holds the record's name."),
        "eyebrow" => text("A small word over the title: what kind of record it is."),
        "tags" => list.(item, "What state the record is in, under the title."),
        "meta" => list.(item, "Lines of text after the tags."),
        "actions" =>
          list.(
            %{
              "type" => "object",
              "properties" => %{
                "name" => @own_name,
                "run" =>
                  Map.put(
                    name,
                    "description",
                    "An update action, or a generic action that takes the record's id as " <>
                      "record_id, run with no input."
                  ),
                "label" => text("The button's words (default: the action's)."),
                "visible" =>
                  Map.put(name, "description", "A boolean field: the button is there while true."),
                "variant" => %{"type" => "string", "enum" => ~w(primary secondary quiet)},
                "title" => text("A tooltip on the button.")
              },
              "required" => ["name", "run"],
              "additionalProperties" => false
            },
            "Buttons that act on the record."
          )
      },
      "required" => ["context", "title"],
      "additionalProperties" => false
    }
  end

  defp document_pane_schema(name) do
    %{
      "type" => "object",
      "description" =>
        "Shows the document of a context's record beside the detail that renders it.",
      "properties" => %{
        "name" => @own_name,
        "context" => Map.put(name, "description", "The context whose record has the document."),
        "source" =>
          Map.put(
            name,
            "description",
            "The public field of that record that holds the document: a map with a url."
          ),
        "regions" =>
          Map.put(name, "description", "The public field that holds places on its pages."),
        "shown_when" =>
          Map.put(
            name,
            "description",
            "A public true/false field of that record: the document is shown at first " <>
              "where it is true."
          ),
        "label" => text("The words on the switch that shows the document."),
        "description" => text("Words beside the switch.")
      },
      "required" => ["name", "context", "source"],
      "additionalProperties" => false
    }
  end

  defp text(description, max_length \\ 120),
    do: %{"type" => "string", "maxLength" => max_length, "description" => description}

  defp text_map(description) do
    %{
      "type" => "object",
      "additionalProperties" => %{"type" => "string"},
      "description" => description
    }
  end

  defp badge_text_schema,
    do: text_map(~s(Display text per badge value, e.g. {"true": "Active"}.))

  defp badge_help_schema do
    text_map(~s(A one-line tooltip per badge value, e.g. {"active": "Currently in force"}.))
  end

  defp badge_tones_schema do
    %{
      "type" => "object",
      "additionalProperties" => %{
        "type" => "string",
        "enum" => Enum.map(AshA2ui.RowLayout.tones(), &Atom.to_string/1)
      },
      "description" => "Semantic tone per badge value, e.g. {\"true\": \"success\"}."
    }
  end

  defp mark_schema(name, description) do
    %{
      "type" => "object",
      "properties" => %{"calc" => name},
      "required" => ["calc"],
      "additionalProperties" => false,
      "description" => description
    }
  end

  defp receipt_schema(name, description) do
    %{
      "anyOf" => [
        %{"type" => "boolean", "enum" => [true]},
        %{
          "type" => "object",
          "properties" => %{"calc" => name},
          "required" => ["calc"],
          "additionalProperties" => false
        }
      ],
      "description" => description
    }
  end

  # What a component with a source takes besides the rest, when the host has sources.
  defp source_properties(_name, sources) when sources == %{}, do: %{}

  defp source_properties(name, sources) do
    row_names = %{"type" => "array", "maxItems" => 64, "items" => name}

    %{
      "source" => %{
        "type" => "string",
        "enum" => sources |> Map.keys() |> Enum.sort(),
        "description" =>
          "What a #{Enum.join(Sources.kinds(), ", ")} reads (required on them). " <>
            Sources.describe(sources)
      },
      "type" => %{
        "type" => "string",
        "enum" => Enum.map(AshA2ui.Chart.types(), &Atom.to_string/1),
        "description" => "Charts (required): how the rows are drawn."
      },
      "x" => Map.put(name, "description", "Charts (required): the row key of the x axis."),
      "y" =>
        Map.put(row_names, "description", "Charts (required): a series per row key, in order."),
      "band" => %{
        "type" => "array",
        "minItems" => 2,
        "maxItems" => 2,
        "items" => %{"anyOf" => [%{"type" => "number"}, name]},
        "description" => "Line charts: a shaded range, two numbers or two row keys."
      },
      "rules" =>
        Map.put(
          row_names,
          "description",
          "Calibration charts: row keys that hold a threshold on the x axis."
        ),
      "events" =>
        Map.put(
          name,
          "description",
          "Line and dots charts: the row key that holds what happened along the x axis."
        ),
      "params" =>
        Map.put(
          row_names,
          "description",
          "Charts and reports: the source's parameters the reader fills in (default: all)."
        ),
      "param_placeholders" => text_map("Reports: a placeholder per parameter."),
      "window" => %{
        "type" => "object",
        "properties" => %{
          "unit" => %{
            "type" => "string",
            "enum" => Enum.map(AshA2ui.Tape.units(), &Atom.to_string/1)
          },
          "count" => %{
            "type" => "integer",
            "minimum" => 1,
            "maximum" => Parser.max_window_count()
          }
        },
        "required" => ["unit", "count"],
        "additionalProperties" => false,
        "description" =>
          ~s(Tapes: how far back it goes, e.g. {"unit": "hours", "count": 24} ) <>
            "(default: what the source says)."
      },
      "live_end" => %{
        "type" => "boolean",
        "description" => "Tapes: whether the end of the window is the present."
      },
      "limit" => %{
        "type" => "integer",
        "minimum" => 1,
        "maximum" => AshA2ui.LogTail.max_limit(),
        "description" => "Log tails: how many lines are kept, the newest ones."
      },
      "follow" => %{
        "type" => "boolean",
        "description" => "Log tails: whether new lines are shown as they arrive."
      }
    }
  end

  defp component_schema(name, name_list, resource_names, sources) do
    kinds =
      ~w(table form detail) ++
        for(kind <- Sources.kinds(), Sources.names(sources, kind) != [], do: to_string(kind))

    %{
      "type" => "object",
      "properties" => %{
        "kind" => %{
          "type" => "string",
          "enum" => kinds,
          "description" =>
            "table renders records of a read action; form renders a create/update form; " <>
              "detail renders a context's selected record." <>
              if(sources == %{},
                do: "",
                else:
                  " The others read a source: chart and report show the rows of one, tree " <>
                    "what is inside what, graph what is connected, diff two sides of one " <>
                    "thing, log_tail lines as they arrive, tape moments in a window, " <>
                    "receipt where a value came from."
              )
        },
        "name" => Map.put(name, "description", "Distinguishing name (every kind but a form)."),
        "label" => text("Heading of the component's section (default: its name)."),
        "section" =>
          text("Heading that consecutive components naming the same one are shown under."),
        "section_note" =>
          Map.put(
            name,
            "description",
            "Field of the context's record shown under the section's heading."
          ),
        "heading" => text("Tables: the header of the table's own card."),
        "description" => text("Tables: a line under the card's header.", 500),
        "footer_note" =>
          Map.put(
            name,
            "description",
            "Tables: field of the context's record shown under the rows."
          ),
        "footer_link" => %{
          "type" => "object",
          "description" => "Tables: a link under the rows, to a page of this site.",
          "properties" => %{
            "href" =>
              text("An address on this site: it starts with /, # or ?, and has no host.", 2000),
            "label" => text("The link's words.")
          },
          "required" => ["href", "label"],
          "additionalProperties" => false
        },
        "hide_empty" =>
          Map.put(
            name_list,
            "description",
            "Details and tables: fields left out while the record has no value for them. " <>
              "Not a table row layout's title."
          ),
        "fields" =>
          Map.put(
            name_list,
            "description",
            "Fields shown, in order. Omit to infer (public attributes for tables, the " <>
              "create action's accepts for forms). Form fields must be accepted by the " <>
              "form's actions."
          ),
        "read_action" =>
          Map.put(name, "description", "Read action for tables (default: primary read)."),
        "create_action" => Map.put(name, "description", "Create action the form submits."),
        "update_action" => Map.put(name, "description", "Update action the form submits."),
        "row_actions" =>
          Map.put(
            name_list,
            "description",
            "Actions rendered as per-row buttons (update/destroy/generic actions of the resource)."
          ),
        "query" => Map.put(name, "description", "Name of a declared query (tables only)."),
        "resource" => %{
          "type" => "string",
          "enum" => resource_names,
          "description" =>
            "Related table (tables only): the resource this table reads when it is not " <>
              "the surface's, scoped by a context via context_filter/require_context " <>
              "(e.g. a selected user's orders). Its fields, query, context_filter keys, " <>
              "source paths and links refer to this resource. Read-only: no row_actions " <>
              "or sections."
        },
        "context_filter" => %{
          "type" => "object",
          "additionalProperties" => name,
          "description" =>
            "Table scoping: attribute name -> context name; the context's selected " <>
              "record id filters the table."
        },
        "require_context" =>
          Map.put(
            name_list,
            "description",
            "Contexts that must be selected before the table reads."
          ),
        "select_context" =>
          Map.put(
            name,
            "description",
            "Context a table row's Select button selects into (master/detail)."
          ),
        "context" =>
          Map.put(
            name,
            "description",
            "The context a detail component renders (required on detail), or whose record " <>
              "a form edits." <>
              if(sources == %{},
                do: "",
                else:
                  " On a tree or a graph, the context an entry is selected in; on a diff, a " <>
                    "log_tail or a receipt, the one that selects what is shown."
              )
          ),
        "display" => %{
          "type" => "string",
          "enum" => ~w(list rows cards compact board calendar timeline matrix),
          "description" =>
            "Tables only: \"calendar\" shows the records on a month, week or day " <>
              "grid placed by date_field; it needs date_field and a query (the query " <>
              "reads only the visible window). \"board\" shows source-less sections " <>
              "as lanes side by side (optionally split into swimlanes); it needs " <>
              "sections without a source and a row_layout. \"timeline\" lists the " <>
              "records oldest first by date_field, each led by its date; it needs " <>
              "date_field. \"matrix\" shows a grid with a row per row_field value, " <>
              "a column per column_field value and cell_field in each cell; it needs " <>
              ~s(all three. "rows" and "cards" draw each record with its row_layout, ) <>
              "which they need; \"compact\" is a dense list, for a narrow layout column. " <>
              "Default \"list\"."
        },
        "date_field" =>
          Map.put(
            name,
            "description",
            "Calendar and timeline tables: the date or datetime attribute that places " <>
              "each record."
          ),
        "row_field" =>
          Map.put(
            name,
            "description",
            "Matrix tables: the attribute whose values are the rows."
          ),
        "column_field" =>
          Map.put(
            name,
            "description",
            "Matrix tables: the attribute whose values are the columns."
          ),
        "cell_field" =>
          Map.put(name, "description", "Matrix tables: the attribute shown in each cell."),
        "cell_mark" =>
          mark_schema(
            name,
            "Matrix tables: the mark of each cell, whether it is a fact, a suggestion or not " <>
              "known. Its calc is <cell_field>_mark."
          ),
        "cell_evidence" =>
          mark_schema(
            name,
            "Matrix tables: what the evidence for each cell comes to, which decides its mark. " <>
              "Declare it in place of cell_mark; its calc is <cell_field>_evidence."
          ),
        "cell_assurance" =>
          mark_schema(
            name,
            "Matrix tables: how many of five steps each cell has passed. Its calc is " <>
              "<cell_field>_assurance."
          ),
        "cell_disagreement" =>
          mark_schema(
            name,
            "Matrix tables: how far the sources of each cell disagree. Its calc is " <>
              "<cell_field>_disagreement."
          ),
        "cell_receipt" =>
          mark_schema(
            name,
            "Matrix tables: a button in each cell that opens its receipt, for a surface with " <>
              "a receipt component. Its calc is the field that holds the address."
          ),
        "cell_sign" => %{
          "type" => "string",
          "enum" => ["yes_no"],
          "description" =>
            "Matrix tables: draws each cell as a tick or a cross. Declare it where cell_field " <>
              "is a boolean. It goes with a cell_mark or a cell_evidence, or without."
        },
        "end_date_field" =>
          Map.put(
            name,
            "description",
            "Calendar tables (optional): a date or datetime attribute holding each " <>
              "record's end; records overlapping the window are shown."
          ),
        "granularity" => %{
          "type" => "string",
          "enum" => Enum.map(AshA2ui.Calendar.granularities(), &Atom.to_string/1),
          "description" => "Calendar tables: the visible window (default \"month\")."
        },
        "granularities" => %{
          "type" => "array",
          "items" => %{
            "type" => "string",
            "enum" => Enum.map(AshA2ui.Calendar.granularities(), &Atom.to_string/1)
          },
          "description" =>
            "Calendar tables: the window sizes the user may switch between " <>
              "(default: only granularity)."
        },
        "primary_action" => %{
          "type" => "object",
          "description" =>
            "Tables: the row click drawn as one button per row, its label and variant " <>
              "picked by a field's value.",
          "properties" => %{
            "label_from" =>
              Map.put(
                name,
                "description",
                "Field whose value picks the row's label and variant."
              ),
            "labels" => %{
              "type" => "object",
              "additionalProperties" => %{"type" => "string", "maxLength" => 60},
              "description" => "Button label per label_from value, e.g. {\"review\": \"Review\"}."
            },
            "variants" => %{
              "type" => "object",
              "additionalProperties" => %{
                "type" => "string",
                "enum" => Enum.map(AshA2ui.PrimaryAction.variants(), &Atom.to_string/1)
              },
              "description" =>
                "Button variant per label_from value, e.g. {\"review\": \"primary\"}."
            },
            "label" => %{
              "type" => "string",
              "description" => "Label for values without one (default: the row click's)."
            },
            "variant" => %{
              "type" => "string",
              "enum" => Enum.map(AshA2ui.PrimaryAction.variants(), &Atom.to_string/1),
              "description" => "Variant for values without one. Default \"default\"."
            }
          },
          "additionalProperties" => false
        },
        "row_layout" => %{
          "type" => "object",
          "description" => "Card-style table rows: a title header plus a labeled metadata grid.",
          "properties" => %{
            "title" => Map.put(name, "description", "Field rendered as the card heading."),
            "badge" => Map.put(name, "description", "Field rendered as a status badge."),
            "badge_text" => badge_text_schema(),
            "badge_tones" => badge_tones_schema(),
            "badge_help" => badge_help_schema(),
            "trailing" =>
              Map.put(name_list, "description", "Fields at the end of the row, right-aligned."),
            "expand" =>
              Map.put(name_list, "description", "Fields shown only when the row is opened."),
            "expand_label" => text("The words on what opens the expand fields."),
            "leading" =>
              Map.put(name, "description", "Field drawn before the title as a short code."),
            "group_by" =>
              Map.put(
                name,
                "description",
                "Field whose value heads a group of consecutive rows; sort by it."
              ),
            "group_subtitle" =>
              Map.put(name, "description", "Field drawn under the group's header."),
            "group_icon" => text("Icon name for the group headers.", 64),
            "receipt" =>
              receipt_schema(
                name,
                "A button that opens the receipt of the record, for a surface with a " <>
                  "receipt component. true reads the address from <title>_receipt."
              ),
            "mark" =>
              mark_schema(
                name,
                "The mark of the record's title, whether it is a fact, a suggestion or not " <>
                  "known. Its calc is <title>_mark."
              ),
            "evidence" =>
              mark_schema(
                name,
                "What the evidence for the record's title comes to, which decides its mark. " <>
                  "Declare it in place of mark; its calc is <title>_evidence."
              ),
            "assurance" =>
              mark_schema(
                name,
                "How many of five steps the record's title has passed. Its calc is " <>
                  "<title>_assurance."
              ),
            "disagreement" =>
              mark_schema(
                name,
                "How far the sources of the record's title disagree. Its calc is " <>
                  "<title>_disagreement."
              ),
            "meta" =>
              Map.put(
                name_list,
                "description",
                "Fields in the metadata grid (defaults to the rest)."
              ),
            "columns" => %{"type" => "integer", "minimum" => 1, "maximum" => 6}
          },
          "required" => ["title"],
          "additionalProperties" => false
        },
        "columns" => %{
          "type" => "array",
          "maxItems" => 64,
          "description" =>
            "Tables only: how the data grid draws a field's cell beyond its value. " <>
              "The fields a column reads from must be table fields; they are drawn " <>
              "inside it, not as columns of their own.",
          "items" => %{
            "type" => "object",
            "properties" => %{
              "name" => Map.put(name, "description", "The table field this column draws."),
              "subtitle" =>
                Map.put(name, "description", "Field drawn as a second line under the value."),
              "icon" =>
                Map.put(
                  name,
                  "description",
                  "Field whose value picks an icon before the value."
                ),
              "icon_names" => %{
                "type" => "object",
                "additionalProperties" => %{
                  "type" => "string",
                  "enum" => Enum.map(AshA2ui.Column.icons(), &Atom.to_string/1)
                },
                "description" => "Icon per icon value, e.g. {\"high\": \"alert\"}."
              },
              "icon_tones" => %{
                "type" => "object",
                "additionalProperties" => %{
                  "type" => "string",
                  "enum" => Enum.map(AshA2ui.RowLayout.tones(), &Atom.to_string/1)
                },
                "description" => "Tone per icon value, e.g. {\"high\": \"danger\"}."
              },
              "icon_labels" => %{
                "type" => "object",
                "additionalProperties" => %{"type" => "string"},
                "description" => "Accessible label per icon value (default: the humanized value)."
              },
              "more" =>
                Map.put(
                  name,
                  "description",
                  "Field counting the cell's values; 2 or more adds a \"+N more\" tag."
                ),
              "detail" =>
                Map.put(
                  name,
                  "description",
                  "Field whose value picks a detail line under the value."
                ),
              "detail_date" =>
                Map.put(
                  name,
                  "description",
                  "Date field put in place of {date} in the detail text."
                ),
              "detail_value" =>
                Map.put(
                  name,
                  "description",
                  "Field put, as it is, in place of {value} in the detail text."
                ),
              "detail_text" => %{
                "type" => "object",
                "additionalProperties" => %{"type" => "string"},
                "description" =>
                  "Detail text per detail value, e.g. {\"overdue\": \"Overdue since {date}\"}."
              },
              "detail_icon_names" => %{
                "type" => "object",
                "additionalProperties" => %{
                  "type" => "string",
                  "enum" => Enum.map(AshA2ui.Column.icons(), &Atom.to_string/1)
                },
                "description" => "Icon before the detail line per detail value."
              },
              "detail_icon_tones" => %{
                "type" => "object",
                "additionalProperties" => %{
                  "type" => "string",
                  "enum" => Enum.map(AshA2ui.RowLayout.tones(), &Atom.to_string/1)
                },
                "description" => "Tone of that icon per detail value."
              }
            },
            "required" => ["name"],
            "additionalProperties" => false
          }
        },
        "groups" => %{
          "type" => "array",
          "maxItems" => 64,
          "description" => "Labeled N-column sections of form fields (forms only).",
          "items" => %{
            "type" => "object",
            "properties" => %{
              "name" => @own_name,
              "label" => %{"type" => "string"},
              "columns" => %{"type" => "integer", "minimum" => 1, "maximum" => 6},
              "fields" => name_list
            },
            "required" => ["name", "fields"],
            "additionalProperties" => false
          }
        },
        "nested_forms" => %{
          "type" => "array",
          "maxItems" => 64,
          "description" =>
            "Nested relationship sub-forms (forms only), named by the action argument a " <>
              "manage_relationship change consumes on the form's create/update actions. " <>
              "The interaction mode (pick existing vs. create inline) is inferred from that change.",
          "items" => %{
            "type" => "object",
            "properties" => %{
              "name" =>
                Map.put(
                  name,
                  "description",
                  "The action argument this nested form edits (managed by manage_relationship)."
                ),
              "label" => %{"type" => "string", "maxLength" => 120},
              "fields" =>
                Map.put(
                  name_list,
                  "description",
                  "Destination attributes rendered as sub-form inputs (create-inline mode)."
                ),
              "option_label" =>
                Map.put(
                  name,
                  "description",
                  "Destination attribute shown as the pick-existing option label."
                ),
              "option_value" =>
                Map.put(name, "description", "Destination attribute submitted as the value."),
              "option_sort" =>
                Map.put(name, "description", "Destination attribute options are sorted by."),
              "option_limit" => %{"type" => "integer", "minimum" => 1, "maximum" => 500},
              "option_search" =>
                Map.put(
                  name_list,
                  "description",
                  "Destination string attributes searched; makes the pick-existing select searchable."
                )
            },
            "required" => ["name"],
            "additionalProperties" => false
          }
        },
        "sections" => %{
          "type" => "object",
          "description" =>
            "Dynamic table sets (tables only): this table becomes a template expanded at " <>
              "render time into one concrete table per section, each scoped by scope_by == " <>
              "the section's value. With a source, one section per record of the source " <>
              "resource (allowlisted; its read is authorized). Without a source, one " <>
              "section per enumerated value of scope_by (an Ash.Type.Enum or one_of " <>
              "attribute) — a board's lanes, optionally split by swimlanes_by into rows. " <>
              "A composed board may expand to at most #{@max_composed_cells} cells (lanes x " <>
              "swimlanes). Board totals count only the listed swimlanes: records whose " <>
              "swimlane attribute is nil appear in no row, so map nil to a value of its own " <>
              "with a calculation and swimlane by that.",
          "properties" => %{
            "source" => %{
              "type" => "string",
              "enum" => resource_names,
              "description" => "The resource whose records enumerate the sections."
            },
            "scope_by" =>
              Map.put(
                name,
                "description",
                "Public attribute of this table's resource each section's reads filter on " <>
                  "(scope_by == <section value>)."
              ),
            "label" =>
              Map.put(
                name,
                "description",
                "Source attribute shown as each section's table heading."
              ),
            "value" =>
              Map.put(
                name,
                "description",
                "Source attribute providing each section's scope value and runtime name " <>
                  "(defaults to the source's primary key)."
              ),
            "read_action" =>
              Map.put(name, "description", "Source read action enumerating the sections."),
            "sort" =>
              Map.put(
                name,
                "description",
                "Source attribute the sections are ordered by (ascending)."
              ),
            "values" => %{
              "type" => "array",
              "items" => %{"type" => "string", "maxLength" => 64},
              "minItems" => 1,
              "maxItems" => 64,
              "description" =>
                "Source-less only: the scope_by values that become lanes, in order " <>
                  "(default: all of them)."
            },
            "labels" => %{
              "type" => "object",
              "additionalProperties" => %{"type" => "string", "maxLength" => 60},
              "description" =>
                "Source-less only: plain-text lane headings per value, e.g. " <>
                  "{\"open\": \"To do\"} (no markup characters)."
            },
            "swimlanes_by" =>
              Map.put(
                name,
                "description",
                "Boards only: a second enumerated attribute splitting the board into rows."
              ),
            "swimlane_values" => %{
              "type" => "array",
              "items" => %{"type" => "string", "maxLength" => 64},
              "minItems" => 1,
              "maxItems" => 64,
              "description" => "The swimlanes_by values that become rows, in order."
            },
            "swimlane_labels" => %{
              "type" => "object",
              "additionalProperties" => %{"type" => "string", "maxLength" => 60},
              "description" => "Plain-text row headings per swimlane value."
            },
            "swimlane_tones" => %{
              "type" => "object",
              "additionalProperties" => %{
                "type" => "string",
                "enum" => Enum.map(AshA2ui.RowLayout.tones(), &Atom.to_string/1)
              },
              "description" => "A tone per swimlane value (row background)."
            },
            "limit" => %{"type" => "integer", "minimum" => 1, "maximum" => 500}
          },
          "required" => ["scope_by"],
          "additionalProperties" => false
        }
      },
      "required" => ["kind"],
      "additionalProperties" => false
    }
    |> Map.update!("properties", &Map.merge(&1, source_properties(name, sources)))
  end

  defp query_schema(name, name_list) do
    %{
      "type" => "object",
      "properties" => %{
        "name" => @own_name,
        "search_fields" => %{
          "type" => "array",
          "maxItems" => 64,
          "items" => %{"anyOf" => [name, name_list]},
          "description" =>
            "String attributes searched case-insensitively; entries are names or " <>
              "relationship paths like [\"author\", \"email\"]."
        },
        "sortable" => Map.put(name_list, "description", "Attributes the client may sort by."),
        "filters" =>
          Map.put(name_list, "description", "Attributes the client may equality-filter on."),
        "hidden_filters" =>
          Map.put(
            name_list,
            "description",
            "Entries of filters that get no picker: the page sets them itself, and " <>
              "they still apply."
          ),
        "range_filters" =>
          Map.put(
            name_list,
            "description",
            "Date/numeric attributes the client may range-filter on."
          ),
        "default_sort" => %{
          "type" => "array",
          "maxItems" => 8,
          "items" => %{
            "type" => "object",
            "properties" => %{
              "field" => name,
              "direction" => %{"type" => "string", "enum" => ["asc", "desc"]}
            },
            "required" => ["field"],
            "additionalProperties" => false
          }
        },
        "presets" => %{
          "type" => "array",
          "maxItems" => 64,
          "description" => "Named server-side composite filters selected by name.",
          "items" => %{
            "type" => "object",
            "properties" => %{
              "name" => @own_name,
              "filter" => %{
                "type" => "object",
                "description" =>
                  "Attribute -> value conditions ANDed together (null means is-nil, " <>
                    "an array means membership)."
              },
              "read_action" => name,
              "calendar_anchor" => %{
                "type" => "integer",
                "minimum" => -366,
                "maximum" => 366,
                "description" =>
                  "Calendar tables only: switching to this preset moves the window to " <>
                    "today plus this many days and clears the picked day."
              }
            },
            "required" => ["name"],
            "additionalProperties" => false
          }
        },
        "default_preset" => name,
        "preset_picker" => %{
          "type" => "boolean",
          "description" =>
            "false when the page selects the preset itself: the presets apply, the " <>
              "picker is not emitted. Defaults to true."
        },
        "apply_on_change" => %{
          "type" => "boolean",
          "description" =>
            "true to apply the query as its controls change (search after a pause), " <>
              "without an Apply click. Defaults to false."
        },
        "page_size" => %{"type" => "integer", "minimum" => 1, "maximum" => 100},
        "max_page_size" => %{"type" => "integer", "minimum" => 1, "maximum" => 100}
      },
      "required" => ["name"],
      "additionalProperties" => false
    }
  end

  defp field_schema(name, name_list) do
    %{
      "type" => "object",
      "properties" => %{
        "name" => name,
        "label" => %{"type" => "string", "maxLength" => 120},
        "widget" => %{
          "type" => "string",
          "enum" => [
            "text_field",
            "text_area",
            "check_box",
            "switch",
            "choice_picker",
            "date_time_input"
          ]
        },
        "format" => %{"type" => "string", "enum" => ["date"]},
        "order" => %{"type" => "integer", "minimum" => 0, "maximum" => 1000},
        "hidden" => %{"type" => "boolean"},
        "source" =>
          Map.put(
            name_list,
            "description",
            "Relationship path a table column reads through, e.g. [\"user\", \"email\"]. Table-only."
          ),
        "relationship" =>
          Map.put(
            name,
            "description",
            "belongs_to relationship this form field selects a record for."
          ),
        "option_label" => name,
        "option_value" => name,
        "option_sort" => name,
        "option_limit" => %{"type" => "integer", "minimum" => 1, "maximum" => 500},
        "option_search" =>
          Map.put(
            name_list,
            "description",
            "Destination string attributes searched; makes a relationship select searchable."
          ),
        "link" => %{
          "anyOf" => [
            Map.put(
              name,
              "description",
              "A public to-one relationship (belongs_to/has_one): the cell links to the " <>
                "related record's surface."
            ),
            %{
              "type" => "object",
              "description" =>
                "A bare-id reference: the surface key that shows the record and the " <>
                  ~s(attribute path holding its id, e.g. {"surface": "user", "path": ) <>
                  ~s(["subject_id"]}.),
              "properties" => %{
                "surface" => %{"type" => "string", "minLength" => 1, "maxLength" => 64},
                "path" => Map.put(name_list, "minItems", 1)
              },
              "required" => ["surface", "path"],
              "additionalProperties" => false
            }
          ],
          "description" =>
            "Render this table/detail field as a reference link. Table/detail only."
        },
        "links" =>
          Map.put(
            name,
            "description",
            "A public to-many relationship (has_many/many_to_many) rendered as a list of " <>
              "reference links. Table/detail only."
          ),
        "link_label" =>
          Map.put(
            name,
            "description",
            "Destination attribute labelling each link (relationship links only)."
          ),
        "link_url" =>
          Map.put(
            name,
            "description",
            "Public field of the same resource that holds this cell's address."
          ),
        "download" => %{
          "type" => "boolean",
          "description" => "With link_url: the link downloads its address."
        },
        "pairs" => %{
          "type" => "boolean",
          "description" => "The value is a list of {term, value} maps, drawn as labeled rows."
        },
        "steps" => %{
          "type" => "boolean",
          "description" => "Details: the value is a list of {label, state} steps, drawn as them."
        },
        "review" =>
          Map.put(
            name,
            "description",
            "Public field that says how this value was filled in: a map with a state."
          ),
        "receipt" =>
          receipt_schema(
            name,
            "A button that opens the receipt of this value, for a surface with a receipt " <>
              "component. true reads the address from <field>_receipt."
          ),
        "mark" =>
          mark_schema(
            name,
            "The mark of this value, whether it is a fact, a suggestion or not known. Declare " <>
              "it on every field whose resource has a public <field>_mark; its calc is that one."
          ),
        "evidence" =>
          mark_schema(
            name,
            "What the evidence for this value comes to, which decides its mark. Declare it in " <>
              "place of mark on every field whose resource has a public <field>_evidence; its " <>
              "calc is that one."
          ),
        "assurance" =>
          mark_schema(
            name,
            "How many of five steps this value has passed. Declare it on every field whose " <>
              "resource has a public <field>_assurance; its calc is that one."
          ),
        "disagreement" =>
          mark_schema(
            name,
            "How far the sources of this value disagree. Declare it on every field whose " <>
              "resource has a public <field>_disagreement; its calc is that one."
          ),
        "field_action" =>
          Map.put(name, "description", "Update action offered as a button beside the field."),
        "field_action_visible" =>
          Map.put(
            name,
            "description",
            "Public field that says, per record, whether field_action is offered."
          ),
        "note" => text("Details: a few words beside the label, how the value came to be."),
        "help" =>
          text(
            "A line of help beside the label (admin catalog): on a form's input and on a card.",
            500
          ),
        "max_length" => %{
          "type" => "integer",
          "minimum" => 1,
          "maximum" => 100_000,
          "description" =>
            "Forms: the most characters a text_field or text_area takes, shown as a counter."
        },
        "required" => %{
          "type" => "boolean",
          "description" =>
            "Forms: true marks the input required though its action takes it optional " <>
              "(admin catalog); with submit_while_empty false the submit waits for it."
        },
        "default_from" =>
          Map.put(
            name,
            "description",
            "Edit forms: a public field of the record whose value the input starts with."
          ),
        "hide_label" => %{
          "type" => "boolean",
          "description" =>
            "Details: true draws the value without its label, which a screen reader still gets. " <>
              "For a value that says what it is."
        },
        "empty_text" => text("What is shown when the record has no value."),
        "badge_text" => badge_text_schema(),
        "badge_tones" => badge_tones_schema(),
        "badge_help" => badge_help_schema()
      },
      "required" => ["name"],
      "additionalProperties" => false
    }
  end

  defp action_schema(name, name_list) do
    %{
      "type" => "object",
      "properties" => %{
        "name" => Map.put(name, "description", "The Ash action this metadata applies to."),
        "label" => %{
          "type" => "string",
          "maxLength" => 120,
          "description" =>
            "Button text for the action (row, bulk and prompt buttons); defaults to the " <>
              "humanized action name."
        },
        "icon" => text("Icon name drawn on the button.", 64),
        "refreshes" =>
          Map.put(
            name_list,
            "description",
            "Table components refreshed after success (default: all)."
          ),
        "prompt_fields" =>
          Map.put(
            name_list,
            "description",
            "Action arguments/accepts collected in a modal prompt before invoking (row actions only)."
          ),
        "prompt_title" => %{"type" => "string", "maxLength" => 120},
        "optimistic" => %{
          "description" =>
            "What the browser shows the moment the row action dispatches (3.86), before the " <>
              ~s|server answers: "remove" takes the row out of its list; {"set": <field>, | <>
              "\"from\": <prompt field>} moves it to the lane whose section value is the typed " <>
              "prompt field's value. The answer replaces the overlay; a failure restores the " <>
              "row and shows why beside it (\"on_failure\").",
          oneOf: [
            %{"type" => "string", "enum" => ["remove"]},
            %{
              "type" => "object",
              "properties" => %{
                "set" => %{"type" => "string", "maxLength" => 120},
                "from" => %{"type" => "string", "maxLength" => 120}
              },
              "required" => ["set", "from"],
              "additionalProperties" => false
            }
          ]
        },
        "on_failure" => %{
          "type" => "string",
          "enum" => ["restore"],
          "description" =>
            "Required with \"optimistic\": restore drops the overlay when the call fails — " <>
              "the row returns — and the error is shown next to the row."
        },
        "visible_when" => %{
          "type" => "object",
          "description" =>
            "Per-record conditions gating the row action (attribute -> value; null means " <>
              "is-nil, an array means membership)."
        },
        "via" => %{
          "type" => "object",
          "description" =>
            "Host-delegated dispatch for a row action: instead of running the Ash action, " <>
              "the handler calls the host's function with a dispatch context (record, actor, " <>
              "action, surface id, context selections) prepended to \"args\". The module must " <>
              "exist in the host runtime and be listed in the resolve's :via_allowlist; row " <>
              "actions only, mutually exclusive with prompt_fields.",
          "properties" => %{
            "mfa" => %{
              "type" => "string",
              "pattern" => "^[A-Z][A-Za-z0-9_.]*\\.[a-zA-Z_][a-zA-Z0-9_?!]*/[0-9]+$",
              "description" =>
                "The delegate as \"Module.function/arity\". Arity is the delegate's full " <>
                  "arity: the dispatch context is prepended to \"args\", so arity = 1 + " <>
                  "length(args)."
            },
            "args" => %{
              "type" => "array",
              "maxItems" => 16,
              "description" => "Extra arguments appended after the dispatch context."
            }
          },
          "required" => ["mfa"],
          "additionalProperties" => false
        }
      },
      "required" => ["name"],
      "additionalProperties" => false
    }
  end

  defp context_schema(name, name_list, resource_names) do
    %{
      "type" => "object",
      "properties" => %{
        "name" => @own_name,
        "resource" => %{"type" => "string", "enum" => resource_names},
        "label" => %{"type" => "string", "maxLength" => 120},
        "option_label" => name,
        "option_value" => name,
        "option_sort" => name,
        "option_limit" => %{"type" => "integer", "minimum" => 1, "maximum" => 500},
        "option_search" => name_list,
        "depends_on" => name,
        "depends_on_path" => name_list,
        "auto_select_single" => %{"type" => "boolean"},
        "picker" => %{"type" => "boolean"}
      },
      "required" => ["name", "resource"],
      "additionalProperties" => false
    }
  end

  # --- internals ----------------------------------------------------------------------

  defp spec_resource(spec, allowlist) when is_map(spec) do
    case Map.fetch(spec, "resource") do
      {:ok, name} when is_binary(name) ->
        case Map.fetch(allowlist, name) do
          {:ok, resource} ->
            {:ok, resource}

          :error ->
            {:error,
             [
               Error.new(
                 "resource",
                 "resource #{inspect(name)} is not available to dynamic surfaces — " <>
                   "use one of: #{Enum.join(Enum.sort(Map.keys(allowlist)), ", ")}"
               )
             ]}
        end

      _missing_or_not_binary ->
        {:error, [Error.new("resource", ~s(the spec must name a "resource" string))]}
    end
  end

  defp spec_resource(_spec, _allowlist),
    do: {:error, [Error.new("", "the surface spec must be a JSON object")]}

  defp spec_title(spec) do
    case Map.get(spec, "title") do
      nil -> {:ok, nil}
      title when is_binary(title) -> Parser.words(title, "title")
      _other -> {:error, [Error.new("title", "title must be a string")]}
    end
  end

  defp require_component(entities) do
    if Enum.any?(entities, &is_struct(&1, AshA2ui.Component)) do
      :ok
    else
      {:error, [Error.new("components", "the spec must declare at least one component")]}
    end
  end

  # A button of the page header is a way to run an action that a host's check of a
  # spec's row actions does not see, and it cannot ask first. So it is only offered
  # where the host has named the surface that has the word on it.
  defp header_actions_need_host(entities, nil) do
    case Enum.find(entities, &match?(%AshA2ui.PageHeader{actions: [_ | _]}, &1)) do
      nil ->
        :ok

      _header ->
        {:error,
         [
           Error.new(
             "page_header.actions",
             "the buttons of a page header are offered only where the host names the " <>
               "surface that has the word on its actions (`actions_from:`)"
           )
         ]}
    end
  end

  defp header_actions_need_host(_entities, _from), do: :ok

  # The host's breadcrumb for the spec's page header (`:crumbs` of resolve/2).
  defp with_crumbs(entities, nil), do: entities

  defp with_crumbs(entities, crumbs) when is_list(crumbs) do
    crumbs = Enum.map(crumbs, &crumb!/1)

    Enum.map(entities, fn
      %AshA2ui.PageHeader{} = header -> %{header | crumbs: crumbs}
      entity -> entity
    end)
  end

  defp with_crumbs(_entities, crumbs),
    do: raise(ArgumentError, "`:crumbs` must be a list, got: #{inspect(crumbs)}")

  defp crumb!(crumb) do
    with true <- is_list(crumb) or is_map(crumb),
         [] <- Enum.map(crumb, &elem(&1, 0)) -- [:label, :href, :page, :live],
         %{label: label, href: href, page: page, live: live}
         when is_binary(label) and label != "" and (is_nil(href) or is_binary(href)) and
                is_atom(page) and live in [nil, :navigate, :patch] <-
           Map.merge(%{label: nil, href: nil, page: nil, live: nil}, Map.new(crumb)) do
      %AshA2ui.PageHeader.Crumb{label: label, href: href, page: page, live: live}
    else
      _other ->
        raise ArgumentError,
              "a crumb takes a :label (a string) and any of :href (a string), :page (an atom) " <>
                "and :live (:navigate or :patch), got: #{inspect(crumb)}"
    end
  end

  # The synthetic standalone-style DSL state the shared transformers,
  # verifiers, ResolvedView, Info, and ActionHandler all consume — the same
  # map shape Spark hands them at compile time, minus a real module.
  defp synthetic_dsl_state(resource, surface_id, entities) do
    %{
      [:a2ui] => %{
        entities: entities,
        opts: [for_resource: resource, surface_id: surface_id]
      },
      :persist => %{module: __MODULE__, extensions: []}
    }
  end

  defp infer_fields(dsl_state) do
    case InferFields.transform(dsl_state) do
      {:ok, dsl_state} -> {:ok, dsl_state}
      {:error, error} -> {:error, [Error.new("", error_text(error))]}
    end
  end

  # The compile-time verifiers, unchanged, in the extension's declared
  # order. Every verifier runs (an LLM correcting several mistakes at once
  # converges faster than one-error-at-a-time).
  defp run_verifiers(dsl_state) do
    AshA2ui.verifiers()
    |> Enum.flat_map(fn verifier ->
      case verifier.verify(dsl_state) do
        :ok -> []
        {:error, %Spark.Error.DslError{} = error} -> [Error.from_dsl_error(error)]
        {:error, error} -> [Error.new("", error_text(error))]
      end
    end)
    |> case do
      [] -> :ok
      errors -> {:error, errors}
    end
  end

  @doc """
  The most tables a composed (source-less) sections block may expand to:
  #{@max_composed_cells} lanes × swimlanes. Every cell is a page read plus a
  count on every render and refresh, so a composed spec gets a hard cap
  even where a declared board may set a higher `limit`.
  """
  @spec max_composed_cells() :: pos_integer
  def max_composed_cells, do: @max_composed_cells

  # Composed surfaces on top of the shared verifiers (which have already
  # passed): a source-less sections block expands to at most
  # @max_composed_cells tables, counted by the same AshA2ui.Board.cell_count/2
  # as the declared limit. (The parser has already refused a board with a
  # `source`.)
  defp validate_composed_sections(dsl_state, resource) do
    dsl_state
    |> Extension.get_entities([:a2ui])
    |> Enum.filter(&is_struct(&1, AshA2ui.Component))
    |> Enum.with_index()
    |> Enum.flat_map(fn {component, index} ->
      composed_sections_errors(component, resource, "components[#{index}].sections")
    end)
    |> case do
      [] -> :ok
      errors -> {:error, errors}
    end
  end

  defp composed_sections_errors(%{sections: nil}, _resource, _path), do: []

  defp composed_sections_errors(
         %{sections: %{source: nil} = sections} = component,
         resource,
         path
       ) do
    table_resource = component.resource || resource

    case AshA2ui.Board.cell_count(table_resource, sections) do
      {:ok, cells} when cells > @max_composed_cells ->
        [
          Error.new(
            path,
            "this board expands to #{cells} cells (lanes x swimlanes); a composed board may " <>
              "have at most #{@max_composed_cells}, since every cell is a page read and a " <>
              "count on every render — narrow values or swimlane_values"
          )
        ]

      _within_cap_or_not_enumerable ->
        []
    end
  end

  defp composed_sections_errors(_component, _resource, _path), do: []

  defp error_text(error) when is_binary(error), do: error
  defp error_text(error) when is_exception(error), do: Exception.message(error)
  defp error_text(error), do: inspect(error)

  defp generate_surface_id(resource) do
    suffix = Base.encode16(:crypto.strong_rand_bytes(4), case: :lower)
    "dyn_#{Macro.underscore(short_name(resource))}_#{suffix}"
  end

  defp short_name(resource) do
    resource |> Module.split() |> List.last()
  end
end
