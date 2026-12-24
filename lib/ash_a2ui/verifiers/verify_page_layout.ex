defmodule AshA2ui.Verifiers.VerifyPageLayout do
  @moduledoc """
  Verifies the record page's own layout (admin catalog 3.5):

    * a `page_header` reads a declared context; its `title`, its items'
      fields (`field`, `tone`, `icon_field`, `help_field`) and its buttons'
      `href`, `visible` and `inputs` fields are public attributes,
      calculations or aggregates of that context's resource; its `eyebrow`
      is not beside the one of a `flow_progress`; each `header_action` has
      exactly one of `run` (an update action of that resource) and `href`,
      under a name unique in the header, and `inputs` only with `run`, each
      named once and an argument of that action or an attribute it accepts;
      `leads_to` (3.102) only on a link, naming an action as `run` would;
    * `pinned_acts` (3.73) is declared once, reads a declared context, has an
      `act`, and its `label` and its acts follow the same rules;
    * a `section_nav` entry names a component that starts a `section` (the
      first component declaring it), under an anchor unique in the nav;
    * `lead` is only on `:detail` components outside any `section`, and
      `visible` only on lead ones, naming a public field of the context's
      resource;
    * an `alert` is only on a `:detail` component, its `message` (when a
      field), `link_href` and `link_label` public fields of the context's
      resource;
    * an alert's `message_link` (3.42) fills the `%{link}` placeholder of
      a `message` text, once: the text names it exactly once, and a text
      naming it declares the link; its `label` and `href` are public fields
      of the context's resource;
    * a `review_summary` is only on an `alert`, which then declares no link
      of its own.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info
  alias AshA2ui.Alert.MessageLink
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)
    entities = Verifier.get_entities(dsl_state, [:a2ui])

    contexts =
      for %AshA2ui.Context{} = context <- entities, into: %{}, do: {context.name, context}

    components = for %AshA2ui.Component{} = component <- entities, do: component

    with :ok <- verify_header(entities, contexts, module),
         :ok <- verify_pinned_acts(entities, contexts, module),
         :ok <- verify_nav(entities, components, module) do
      verify_components(components, contexts, module)
    end
  end

  # --- page_header ---------------------------------------------------------

  defp verify_header(entities, contexts, module) do
    case Enum.find(entities, &is_struct(&1, AshA2ui.PageHeader)) do
      nil -> :ok
      header -> header_error(header, contexts, module) |> eyebrow_error(header, entities, module)
    end
  end

  defp eyebrow_error(:ok, %{eyebrow: eyebrow}, entities, module) when not is_nil(eyebrow) do
    if Enum.any?(entities, &match?(%AshA2ui.FlowProgress{step_eyebrow: true}, &1)) do
      error(
        module,
        [:a2ui, :page_header, :eyebrow],
        "flow_progress has a step_eyebrow, which is in the place of the header's: keep one"
      )
    else
      :ok
    end
  end

  defp eyebrow_error(result, _header, _entities, _module), do: result

  defp header_error(header, contexts, module) do
    error = fn path, message -> error(module, [:a2ui, :page_header | path], message) end

    case contexts[header.context] do
      nil ->
        error.([:context], "page_header reads undeclared context #{inspect(header.context)}")

      %{resource: resource} ->
        if loaded?(resource) do
          header_fields_error(header, resource, error)
        else
          :ok
        end
    end
  end

  # --- pinned_acts ---------------------------------------------------------

  # Its acts are a header's buttons in another place, so the rules are those.
  defp verify_pinned_acts(entities, contexts, module) do
    error = fn path, message -> error(module, [:a2ui, :pinned_acts | path], message) end

    case Enum.filter(entities, &is_struct(&1, AshA2ui.PinnedActs)) do
      [] -> :ok
      [bar] -> pinned_acts_error(bar, contexts[bar.context], error)
      _several -> error.([], "a surface declares `pinned_acts` at most once")
    end
  end

  defp pinned_acts_error(bar, nil, error),
    do: error.([:context], "pinned_acts reads undeclared context #{inspect(bar.context)}")

  defp pinned_acts_error(%{actions: []}, _context, error),
    do: error.([], "pinned_acts has no `act`")

  defp pinned_acts_error(bar, %{resource: resource}, error) do
    if loaded?(resource) do
      refs = [{[:label], bar.label} | action_refs(bar.actions, :act)]

      with :ok <- unknown_refs_error(refs, resource, error),
           do: header_actions_error(bar, :act, resource, error)
    else
      :ok
    end
  end

  defp action_refs(actions, kind) do
    for action <- actions,
        {option, name} <-
          [href: action.href, visible: action.visible] ++
            Enum.map(action.inputs, fn {_argument, field} -> {:inputs, field} end),
        not is_nil(name),
        do: {[kind, action.name, option], name}
  end

  defp unknown_refs_error(refs, resource, error) do
    known = known_field_names(resource)

    case Enum.find(refs, fn {_path, name} -> not MapSet.member?(known, name) end) do
      {path, name} ->
        error.(
          path,
          "#{inspect(name)} is not a public attribute, calculation or aggregate of " <>
            inspect(resource)
        )

      nil ->
        :ok
    end
  end

  defp header_fields_error(header, resource, error) do
    item_refs =
      for item <- header.tags ++ header.meta,
          {option, name} <- [
            field: item.field,
            tone: item.tone,
            icon_field: item.icon_field,
            help_field: item.help_field
          ],
          not is_nil(name),
          do: {[item.kind, item.field, option], name}

    refs = [{[:title], header.title} | item_refs ++ action_refs(header.actions, :header_action)]

    with :ok <- unknown_refs_error(refs, resource, error),
         do: header_actions_error(header, :header_action, resource, error)
  end

  # `kind` is the entity that declares the buttons.
  defp header_actions_error(header, kind, resource, error) do
    duplicate =
      header.actions
      |> Enum.frequencies_by(& &1.name)
      |> Enum.find(fn {_name, count} -> count > 1 end)

    if duplicate do
      {name, _count} = duplicate
      error.([kind, name], "#{kind} #{inspect(name)} is declared twice")
    else
      Enum.find_value(header.actions, :ok, &header_action_error(&1, kind, resource, error))
    end
  end

  defp header_action_error(%{run: nil, href: nil} = action, kind, _resource, error) do
    error.(
      [kind, action.name],
      "#{kind} #{inspect(action.name)} needs `run` (an action) or `href` (a link)"
    )
  end

  defp header_action_error(%{run: run, href: href} = action, kind, _resource, error)
       when not is_nil(run) and not is_nil(href) do
    error.(
      [kind, action.name],
      "#{kind} #{inspect(action.name)} declares both `run` and `href`; pick one"
    )
  end

  defp header_action_error(%{run: nil, inputs: [_ | _]} = action, kind, _resource, error) do
    error.(
      [kind, action.name, :inputs],
      "#{kind} #{inspect(action.name)} declares `inputs` without `run`: a link sends nothing"
    )
  end

  defp header_action_error(%{run: run, leads_to: leads_to} = action, kind, _resource, error)
       when not is_nil(run) and not is_nil(leads_to) do
    error.(
      [kind, action.name, :leads_to],
      "#{kind} #{inspect(action.name)} declares `leads_to` with `run`: a button that runs " <>
        "an action is offered and refused by that one"
    )
  end

  # 3.102: a link that leads to an action is about its record as a button that runs it.
  defp header_action_error(%{run: nil, leads_to: leads_to} = action, kind, resource, error)
       when not is_nil(leads_to),
       do: act_error(action, :leads_to, kind, resource, error)

  defp header_action_error(%{run: nil}, _kind, _resource, _error), do: nil

  defp header_action_error(action, kind, resource, error),
    do: act_error(action, :run, kind, resource, error)

  # An update action of the record, or a generic action that takes the record's id as
  # `record_id`, as a row action's generic action does: either way the act is about its record.
  defp act_error(action, option, kind, resource, error) do
    run = Map.fetch!(action, option)

    case Info.action(resource, run) do
      %{type: :update} = update ->
        inputs_error(action, update, kind, resource, error)

      %{type: :action} = generic ->
        if AshA2ui.PageHeader.takes_record_id?(generic),
          do: nil,
          else:
            error.(
              [kind, action.name, option],
              "#{inspect(run)} is a generic action of #{inspect(resource)} that takes no " <>
                "`record_id` argument, so it cannot be run on the act's record"
            )

      _other ->
        error.(
          [kind, action.name, option],
          "#{inspect(run)} is not an update action of #{inspect(resource)}, nor a generic " <>
            "action of it that takes the record's id as `record_id`"
        )
    end
  end

  # Each of `inputs` is an argument of the action, or an attribute it accepts, and is
  # named once.
  defp inputs_error(%{inputs: inputs} = action, update, kind, resource, error) do
    takes = MapSet.new(Enum.map(update.arguments, & &1.name) ++ List.wrap(update.accept))

    cond do
      name = Enum.find(Keyword.keys(inputs), &(not MapSet.member?(takes, &1))) ->
        error.(
          [kind, action.name, :inputs],
          "#{inspect(name)} is neither an argument of #{inspect(update.name)} nor an " <>
            "attribute it accepts, on #{inspect(resource)}"
        )

      length(Keyword.keys(inputs)) != length(Enum.uniq(Keyword.keys(inputs))) ->
        error.([kind, action.name, :inputs], "an argument of `inputs` is named twice")

      true ->
        nil
    end
  end

  # --- section_nav ---------------------------------------------------------

  defp verify_nav(entities, components, module) do
    case Enum.find(entities, &is_struct(&1, AshA2ui.SectionNav)) do
      nil -> :ok
      nav -> nav_error(nav, components, module)
    end
  end

  defp nav_error(nav, components, module) do
    starts = section_starts(components)

    duplicate =
      nav.items
      |> Enum.frequencies_by(& &1.anchor)
      |> Enum.find(fn {_anchor, count} -> count > 1 end)

    cond do
      duplicate ->
        {anchor, _count} = duplicate

        error(
          module,
          [:a2ui, :section_nav],
          "section_nav anchor #{inspect(anchor)} is used twice"
        )

      item = Enum.find(nav.items, &(&1.component not in starts)) ->
        error(
          module,
          [:a2ui, :section_nav, :nav_item, item.component],
          "nav_item #{inspect(item.component)} does not name the first component of a section " <>
            "(one of: #{Enum.map_join(starts, ", ", &inspect/1)})"
        )

      true ->
        :ok
    end
  end

  # The components each `section` starts with.
  defp section_starts(components) do
    components
    |> Enum.reject(&is_nil(&1.section))
    |> Enum.chunk_by(& &1.section)
    |> Enum.map(&AshA2ui.Component.key(hd(&1)))
  end

  # --- lead, visible, alert ------------------------------------------------

  defp verify_components(components, contexts, module) do
    Enum.find_value(components, :ok, &component_error(&1, contexts, module))
  end

  defp component_error(component, contexts, module) do
    key = AshA2ui.Component.key(component)
    error = fn option, message -> error(module, [:a2ui, :component, key, option], message) end

    case placement_error(component) do
      {option, message} -> error.(option, message)
      nil -> component_fields_error(component, contexts, error)
    end
  end

  defp placement_error(%{lead: true, name: name}) when name != :detail,
    do: {:lead, "only :detail components can be lead"}

  defp placement_error(%{lead: true, section: section}) when not is_nil(section),
    do: {:lead, "a lead component sits above the sections, so it takes no `section`"}

  defp placement_error(%{lead: false, visible: visible}) when not is_nil(visible),
    do: {:visible, "`visible` gates lead components only"}

  defp placement_error(%{alert: alert, name: name}) when not is_nil(alert) and name != :detail,
    do: {:alert, "only :detail components can be drawn as an alert"}

  defp placement_error(%{review_summary: summary, alert: nil}) when not is_nil(summary),
    do: {:review_summary, "a review summary is an alert's: declare `alert` on the component"}

  defp placement_error(%{review_summary: summary, alert: alert})
       when not is_nil(summary) and (not is_nil(alert.link_href) or not is_nil(alert.link_label)),
       do:
         {:review_summary,
          "a review summary draws the alert's link: drop the alert's `link_href` and `link_label`"}

  defp placement_error(%{alert: %AshA2ui.Alert{} = alert}), do: message_link_error(alert)

  defp placement_error(_component), do: nil

  # 3.42: a message_link fills the `%{link}` of a message text, once.
  defp message_link_error(%{message: message, message_link: link}) do
    placeholders =
      if is_binary(message),
        do: length(String.split(message, MessageLink.placeholder())) - 1,
        else: 0

    cond do
      link && not is_binary(message) ->
        {:alert,
         "a message_link fills the `%{link}` of a message text: declare `message` as a " <>
           "string naming `%{link}`"}

      link && placeholders != 1 ->
        {:alert, "the message text must name `%{link}` exactly once, where the link goes"}

      is_nil(link) and placeholders > 0 ->
        {:alert, "the message text names `%{link}`: declare its `message_link`"}

      true ->
        nil
    end
  end

  defp component_fields_error(%{name: :detail} = component, contexts, error) do
    resource = contexts[component.context] && contexts[component.context].resource

    if resource && loaded?(resource) do
      known = known_field_names(resource)

      component
      |> component_refs()
      |> Enum.find_value(fn {option, name} ->
        unknown_field_error(known, resource, option, name, error)
      end)
    end
  end

  defp component_fields_error(_component, _contexts, _error), do: nil

  # The fields a component names beside its `fields`: its gate and its alert's.
  defp component_refs(component) do
    alert =
      case component.alert do
        nil ->
          []

        alert ->
          link = alert.message_link

          [
            message: if(is_atom(alert.message), do: alert.message),
            link_href: alert.link_href,
            link_label: alert.link_label,
            message_link: link && link.label,
            message_link: link && link.href
          ]
      end

    Enum.reject([visible: component.visible] ++ alert, fn {_option, name} -> is_nil(name) end)
  end

  defp unknown_field_error(known, resource, option, name, error) do
    if not MapSet.member?(known, name) do
      error.(
        option,
        "#{inspect(name)} is not a public attribute, calculation or aggregate of " <>
          inspect(resource)
      )
    end
  end

  defp loaded?(resource), do: Code.ensure_loaded?(resource) and Info.resource?(resource)

  defp known_field_names(resource) do
    [
      Info.public_attributes(resource),
      Info.public_calculations(resource),
      Info.public_aggregates(resource)
    ]
    |> Enum.concat()
    |> MapSet.new(& &1.name)
  end

  defp error(module, path, message),
    do: {:error, DslError.exception(module: module, path: path, message: message)}
end
