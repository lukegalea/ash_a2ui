# Records what a person has open and the refreshes that find them at it, for Storybook (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_refresh.exs
#
# Each fixture is `{messages, scenes}`. A scene is what the server sends from the surface on: `open` is the answer to the
# person's own call, and every other key is a refresh that nobody asked for, after what somebody else did. Beside each
# refresh, `<name>_before` is the same refresh as a server sent it before `AshA2ui.Refresh`, the whole data model at `/`.

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.{ActionHandler, Dynamic, Info, Refresh}
alias AshA2ui.Test.Desk.{Item, ItemCellsUI, ItemStepsUI, ItemsUI, Person, Step}

defmodule AshA2ui.Probe.Desk do
  @moduledoc false

  def opts(catalog), do: [actor: %{id: "ada"}, catalog: catalog]

  def surface(%Dynamic.Surface{} = ui, opts), do: Dynamic.build_surface(ui, opts)
  def surface(ui, opts), do: Info.build_surface(ui, opts)

  # The person's own calls, one after the other, as `{messages, what the server remembers}`.
  def calls(ui, opts, calls) do
    [%{"createSurface" => %{"surfaceId" => id}}] = built = surface(ui, opts)
    held = Refresh.track(Refresh.new(), built)

    Enum.map_reduce(calls, held, fn {name, context}, held ->
      message = call(id, name, context)
      {_outcome, answer} = handle(ui, message, opts)
      {answer, Refresh.track(held, answer, message)}
    end)
  end

  # What the server sends now, and what it sent before `AshA2ui.Refresh`: the whole model, at `/`.
  def refresh(ui, held, opts) do
    model = model(ui, opts)
    {messages, _held} = Refresh.messages(ui, [model], held, opts)
    {messages, [model]}
  end

  # `name` is what is sent now, and `name_before` what was sent before.
  def scenes(refreshes) do
    Enum.reduce(refreshes, %{}, fn
      {name, {now, before}}, scenes -> Map.merge(scenes, %{name => now, "#{name}_before" => before})
      {name, messages}, scenes -> Map.put(scenes, name, messages)
    end)
  end

  defp model(%Dynamic.Surface{} = ui, opts), do: Dynamic.build_data_model(ui, opts)
  defp model(ui, opts), do: Info.build_data_model(ui, opts)

  defp handle(%Dynamic.Surface{} = ui, message, opts), do: Dynamic.handle_action(ui, message, opts)
  defp handle(ui, message, opts), do: ActionHandler.handle(ui, message, opts)

  defp call(surface_id, name, context) do
    %{
      "version" => "1.0",
      "callAgentFunction" => %{
        "surfaceId" => surface_id,
        "functionCallId" => "call",
        "callFunction" => %{
          "@call" => "ashAction",
          "catalogId" => AshA2ui.Encoder.ash_catalog_id(),
          "args" => %{"name" => name, "sourceComponentId" => "probe", "context" => context}
        }
      }
    }
  end

  def change!(item, attrs) do
    Item
    |> Ash.get!(item.id, authorize?: false)
    |> Ash.Changeset.for_update(:update, %{}, authorize?: false)
    |> Ash.Changeset.force_change_attributes(attrs)
    |> Ash.update!(authorize?: false)
  end

  # What `fun` gives while `attrs` hold, and the item as it was again.
  def while(item, attrs, fun) do
    was = Map.take(item, Map.keys(attrs))
    change!(item, attrs)
    result = fun.()
    change!(item, was)
    result
  end
end

alias AshA2ui.Probe.Desk

ann = Recording.create!(Person, %{name: "Ann"})
bob = Recording.create!(Person, %{name: "Bob"})

item = fn attrs -> Recording.create!(Item, Map.merge(%{due_on: ~D[2026-03-02]}, attrs)) end
_boiler = item.(%{title: "Boiler inspection"})

roof = item.(%{title: "Roof repair", fee: "120.00", person_id: ann.id, reason: "", version: 1})
_windows = item.(%{title: "Window cleaning"})
Recording.create!(Step, %{body: "Order the tiles", item_id: roof.id})

# What somebody else writes while the person is at work: an item that comes first in the list, so that every row moves.
first = %{title: "Access cards"}

meanwhile = fn fun ->
  added = item.(first)
  result = fun.()
  Ash.destroy!(added, authorize?: false)
  result
end

{:ok, composed} =
  Dynamic.resolve(
    %{
      "resource" => "Item",
      "components" => [
        %{"kind" => "table", "fields" => ["title", "due_on"], "row_actions" => ["destroy"]},
        %{
          "kind" => "form",
          "fields" => ["title", "due_on", "urgent"],
          "create_action" => "create",
          "update_action" => "update"
        }
      ]
    },
    allowlist: Dynamic.allowlist([Item]),
    surface_id: "composed_desk"
  )

edits = fn ui, opts, held ->
  scene = fn attrs -> Desk.while(roof, attrs, fn -> Desk.refresh(ui, held, opts) end) end

  %{
    "changed" =>
      scene.(%{title: "Roof repair, north side", due_on: ~D[2026-04-01], urgent: true, person_id: bob.id}),
    "sealed" => scene.(%{sealed: true}),
    "gone" => scene.(%{kept_by: "grace"})
  }
end

for {name, catalog} <- [{"basic", :basic}, {"admin", :admin_v1}] do
  opts = Desk.opts(catalog)

  scenes = fn ui, calls, refreshes ->
    {open, held} = Desk.calls(ui, opts, calls)
    held |> refreshes.() |> Map.put("open", open) |> Desk.scenes()
  end

  moved = fn ui -> fn held -> %{"moved" => meanwhile.(fn -> Desk.refresh(ui, held, opts) end)} end end

  prompt = fn held ->
    Map.merge(moved.(ItemsUI).(held), %{
      "gone" => Desk.while(roof, %{state: :done}, fn -> Desk.refresh(ItemsUI, held, opts) end),
      "sealed" => Desk.while(roof, %{sealed: true}, fn -> Desk.refresh(ItemsUI, held, opts) end)
    })
  end

  edit = [{"start_edit", %{"recordId" => roof.id}}]
  refused = {"submit_form", %{"values" => %{"title" => "No", "due_on" => "2026-05-01"}}}
  step = %{"index" => 0, "values" => %{"title" => "Paint the hall"}}

  fixture = %{
    messages: Desk.surface(ItemsUI, opts),
    scenes: %{
      "list" => scenes.(ItemsUI, [], moved.(ItemsUI)),
      "create" => scenes.(ItemsUI, [{"start_create", %{}}, refused], moved.(ItemsUI)),
      "edit" => scenes.(ItemsUI, edit, &edits.(ItemsUI, opts, &1)),
      "prompt" => scenes.(ItemsUI, [{"prompt", %{"action" => "complete", "recordId" => roof.id}}], prompt)
    }
  }

  Recording.write!("refresh_#{name}_payload", fixture)

  Recording.write!("refresh_steps_#{name}_payload", %{
    messages: Desk.surface(ItemStepsUI, opts),
    scenes: %{"create" => scenes.(ItemStepsUI, [{"start_create", %{}}, {"wizard_next", step}], moved.(ItemStepsUI))}
  })

  Recording.write!("refresh_cells_#{name}_payload", %{
    messages: Desk.surface(ItemCellsUI, opts),
    scenes: %{"list" => scenes.(ItemCellsUI, [], moved.(ItemCellsUI))}
  })

  Recording.write!("refresh_composed_#{name}_payload", %{
    messages: Desk.surface(composed, opts),
    scenes: %{
      "create" => scenes.(composed, [{"start_create", %{}}], moved.(composed)),
      "edit" => scenes.(composed, edit, &edits.(composed, opts, &1))
    }
  })
end
