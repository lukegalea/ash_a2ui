defmodule AshA2ui.RefusalTest do
  @moduledoc """
  Why an act cannot be done now (`AshA2ui.Refusal`, admin catalog 3.74): the one
  rule refuses the action on the server, whoever runs it, and is what a surface
  reads for its words; nothing but an empty list reads as "it can be done".
  """

  # Not async: the catalog is application config.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias Ash.Error.Invalid
  alias AshA2ui.{ActionHandler, Info}
  alias AshA2ui.Refusal.Refused
  alias AshA2ui.Test.{Messages, Parcel, ParcelsUI, SchemaHelper}

  @manager %{id: "m1", role: :manager}
  @clerk %{id: "c1", role: :clerk}
  @visitor %{id: "v1", role: :visitor}

  @unknown "Whether this can be done now is not known."
  @withheld "A reason is withheld. You do not have access to it."
  @unreadable "There is a reason that could not be read."
  @hidden "It depends on something that you do not have access to."

  setup do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    # Ash computes in linked tasks, and one that is left when another raises takes the test with it.
    Application.put_env(:ash, :disable_async?, true)

    on_exit(fn ->
      Application.delete_env(:ash, :disable_async?)
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(Parcel)
    end)
  end

  defp parcel(says, attrs \\ %{}) do
    Ash.create!(Parcel, Map.merge(%{name: "Crate #{says}", says: says}, attrs), authorize?: false)
  end

  defp release(parcel, opts \\ []) do
    parcel
    |> Ash.Changeset.for_update(:release, %{}, Keyword.merge([actor: @manager], opts))
    |> Ash.update()
  end

  defp released?(parcel), do: Ash.get!(Parcel, parcel.id, authorize?: false).released

  defp surface(parcel, opts) do
    selected = %{"parcel" => %{"search" => "", "value" => parcel.id}}
    opts = Keyword.merge([actor: @manager, context_state: selected], opts)

    [%{"createSurface" => surface} = message] = Info.build_surface(ParcelsUI, opts)
    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    surface
  end

  defp row(parcel, opts \\ []),
    do: Enum.find(surface(parcel, opts)["dataModel"]["records"], &(&1["id"] == parcel.id))

  defp chosen(parcel, opts \\ []), do: surface(parcel, opts)["dataModel"]["detail"]["parcel"]

  defp run(name, context, opts \\ []) do
    action = Messages.call(name, "parcels", context)
    ActionHandler.handle(ParcelsUI, action, Keyword.merge([actor: @manager], opts))
  end

  defp value(%{"updateDataModel" => %{"path" => path, "value" => value}}, path), do: value
  defp value(_message, _path), do: nil

  defp written(messages, path, parcel),
    do: messages |> Enum.find_value(&value(&1, path)) |> Enum.find(&(&1["id"] == parcel.id))

  defp said(result) do
    {_ok_or_error, messages} = result
    Messages.feedback(messages)["message"]
  end

  describe "the action" do
    test "runs while nothing speaks against it" do
      assert {:ok, %{released: true}} = release(parcel(:clear))
    end

    test "is refused with every reason while something does" do
      parcel = parcel(:blocked)
      assert {:error, %Invalid{errors: [%Refused{} = error]}} = release(parcel)
      assert error.reasons == ["The fee is not paid.", "The delivery is not confirmed."]
      assert Exception.message(error) =~ "The fee is not paid. The delivery is not confirmed."
      refute released?(parcel)
    end

    test "is refused by an answer that says nothing: missing, no list, not read or failed" do
      for says <- [nil, :no_list, :fails] do
        parcel = parcel(says)
        assert {:error, %{errors: [%Refused{reasons: [:unknown]}]}} = release(parcel)
        refute released?(parcel)
      end
    end

    test "is refused by a reason that could not be read" do
      assert {:error, %{errors: [%Refused{reasons: reasons}]}} = release(parcel(:malformed))
      assert reasons == ["The fee is not paid.", :unreadable]
    end

    test "is refused by reasons that a field policy hides from who runs it" do
      parcel = parcel(:clear)

      recall = fn actor ->
        parcel |> Ash.Changeset.for_update(:recall, %{}, actor: actor) |> Ash.update()
      end

      assert {:error, %{errors: [%Refused{reasons: [:hidden]}]}} = recall.(@clerk)
      assert {:ok, _recalled} = recall.(@manager)

      seal = &(parcel |> Ash.Changeset.for_update(:seal, %{}, actor: &1) |> Ash.update())
      assert {:error, %{errors: [%Refused{reasons: [:hidden]}]}} = seal.(@clerk)
      assert {:ok, _sealed} = seal.(@manager)
    end

    test "reads the reasons again, not those of the record in hand" do
      parcel = Ash.load!(parcel(:clear), :release_reasons, actor: @manager)
      Ash.update!(parcel, %{says: :blocked}, authorize?: false)
      assert {:error, %{errors: [%Refused{}]}} = release(parcel)
    end

    test "reads the reasons with its own context, which can name a world" do
      parcel = parcel(:depot)
      assert {:error, %{errors: [%Refused{reasons: ["The depot is closed."]}]}} = release(parcel)
      assert {:ok, %{released: true}} = release(parcel, context: %{depot: "open"})
    end

    test "is refused in a bulk run and when it destroys" do
      [clear, blocked] = [parcel(:clear), parcel(:blocked)]

      result =
        Ash.bulk_update([clear, blocked], :release, %{},
          actor: @manager,
          strategy: [:atomic, :atomic_batches, :stream],
          return_errors?: true
        )

      assert result.error_count == 1
      assert released?(clear)
      refute released?(blocked)

      charged = parcel(:clear, %{fee: 3})
      assert {:error, %{errors: [%Refused{}]}} = Ash.destroy(charged, actor: @manager)
      assert :ok = Ash.destroy(clear, actor: @manager)
      # It is computed from a fee that a clerk does not see: not even that there is none is said.
      assert {:error, %{errors: [%Refused{reasons: [:hidden]}]}} =
               Ash.destroy(blocked, actor: @clerk)
    end
  end

  describe "a surface" do
    test "carries the words of each rule on the row and on the chosen record" do
      parcel = parcel(:blocked)
      reasons = ["The fee is not paid.", "The delivery is not confirmed."]

      for record <- [row(parcel), chosen(parcel)] do
        assert record["_refused_release"] == reasons
        assert record["_refused_recall"] == reasons
        refute Map.has_key?(record, "_refused_rename")
        refute Map.has_key?(record, "release_reasons")
      end
    end

    test "says nothing against an act only for an empty list" do
      assert row(parcel(:clear))["_refused_release"] == []
      assert row(parcel(nil))["_refused_release"] == [@unknown]
      assert row(parcel(:no_list))["_refused_release"] == [@unknown]

      assert row(parcel(:malformed))["_refused_release"] ==
               ["The fee is not paid.", @unreadable]
    end

    test "keeps what the reader may not read to itself" do
      parcel = parcel(:fee, %{fee: 4711})
      assert row(parcel)["_refused_release"] == ["A fee of 4711 is open."]

      surface = surface(parcel, actor: @clerk)
      assert row(parcel, actor: @clerk)["_refused_release"] == [@withheld]
      assert row(parcel, actor: @clerk)["_refused_recall"] == [@hidden]
      assert chosen(parcel, actor: @clerk)["_refused_recall"] == [@hidden]
      assert row(parcel)["_refused_destroy"] == ["A fee of 4711 is open."]
      assert row(parcel, actor: @clerk)["_refused_destroy"] == [@hidden]
      assert row(parcel(:clear), actor: @clerk)["_refused_destroy"] == [@hidden]
      assert row(parcel)["_refused_seal"] == []
      assert row(parcel, actor: @clerk)["_refused_seal"] == [@hidden]
      refute inspect(surface, limit: :infinity, printable_limit: :infinity) =~ "4711"
    end

    test "offers an act that is refused, and leaves out one that is not the reader's" do
      parcel = parcel(:blocked)
      record = chosen(parcel)
      assert record["_header_action_release"] == true
      assert record["_pinned_act_release"] == true

      record = chosen(parcel, actor: @visitor)
      assert record["_header_action_release"] == false
      assert record["_pinned_act_release"] == false
    end

    test "names the key and the words on the button of an action with a rule, and on no other" do
      surface = surface(parcel(:clear), [])
      components = surface["components"]
      find = fn kind -> Enum.find(components, &(&1["component"] == kind)) end

      said = %{
        "path" => "_refused_release",
        "label" => "Not available now:",
        "unknown" => @unknown
      }

      for kind <- ["entityPage", "pinnedActs"] do
        acts = find.(kind)["actions"] || find.(kind)["header"]["actions"]
        assert Enum.find(acts, &(&1["name"] == "release"))["refusal"] == said
        refute Enum.any?(acts, &(&1["name"] == "touch" and &1["refusal"]))
      end

      refusals =
        Map.new(
          find.("dataGrid")["rowActions"],
          &{get_in(&1, ["context", "action"]), &1["refusal"]}
        )

      assert refusals["release"] == said
      assert refusals["destroy"]["path"] == "_refused_destroy"
      assert refusals["rename"] == nil
    end
  end

  describe "a press" do
    test "is refused with the reasons, in a row, the header and the bar" do
      parcel = parcel(:blocked)

      results = [
        run("invoke", %{"action" => "release", "recordId" => parcel.id}),
        run("page_action", %{"action" => "release", "recordId" => parcel.id}),
        run("page_action", %{
          "action" => "release",
          "recordId" => parcel.id,
          "place" => "pinned_acts"
        })
      ]

      for result <- results do
        assert {:error, _messages} = result
        assert said(result) =~ "The fee is not paid."
        assert said(result) =~ "The delivery is not confirmed."
      end

      refute released?(parcel)
    end

    test "of an act that nothing speaks against runs it, and the record says so" do
      parcel = parcel(:clear)

      assert {:ok, messages} =
               run("page_action", %{"action" => "release", "recordId" => parcel.id},
                 context_state: %{"parcel" => %{"search" => "", "value" => parcel.id}}
               )

      assert released?(parcel)
      assert inspect(messages) =~ "_refused_release"
    end

    test "that is refused reads the rows and the chosen record again, for the button to say why" do
      parcel = parcel(:blocked)
      chosen = [context_state: %{"parcel" => %{"search" => "", "value" => parcel.id}}]
      words = ["The fee is not paid.", "The delivery is not confirmed."]

      {:error, messages} = run("invoke", %{"action" => "release", "recordId" => parcel.id})
      assert written(messages, "/records", parcel)["_refused_release"] == words

      {:error, messages} =
        run("page_action", %{"action" => "release", "recordId" => parcel.id}, chosen)

      assert written(messages, "/records", parcel)["_refused_release"] == words

      assert %{"_refused_release" => ^words} =
               Enum.find_value(messages, &value(&1, "/detail/parcel"))
    end

    test "on a record that is gone reads the rows again, without it" do
      [gone, other] = [parcel(:clear), parcel(:clear)]
      Ash.destroy!(gone, authorize?: false)

      {:error, messages} = run("invoke", %{"action" => "release", "recordId" => gone.id})
      assert written(messages, "/records", other)
      refute written(messages, "/records", gone)
    end

    test "that fails without a rule leaves the rows as they are" do
      gone = parcel(:clear)
      Ash.destroy!(gone, authorize?: false)

      {:error, messages} = run("invoke", %{"action" => "rename", "recordId" => gone.id})
      assert Enum.find_value(messages, &value(&1, "/records")) == nil
    end

    test "does not say what is hidden" do
      parcel = parcel(:fee, %{fee: 4711})

      result =
        run("invoke", %{"action" => "release", "recordId" => parcel.id}, actor: @clerk)

      assert said(result) == @withheld
      refute inspect(result) =~ "4711"
    end
  end

  test "a surface that is read and not acted on has no button, and no reasons" do
    parcel = parcel(:blocked)
    refute Map.has_key?(row(parcel, as_of: DateTime.utc_now()), "_refused_release")
    refute Map.has_key?(chosen(parcel, as_of: DateTime.utc_now()), "_refused_release")
  end

  describe "what does not compile" do
    test "a rule with a condition, which the button would not know" do
      assert output("row_actions [:with_where]", "") =~
               ":with_where is refused by AshA2ui.Refusal with a `where`"
    end

    test "reasons that are no calculation" do
      assert output("", "header_action :a do\n run :no_reasons\n end") =~
               ":no_reasons is refused by AshA2ui.Refusal with :nope, which is not a calculation"
    end

    test "reasons from a field of another record that a policy can hide" do
      assert output("row_actions [:elsewhere]", "") =~
               "which is computed from :fee of AshA2ui.Test.Parcel"
    end

    test "but a rule that its surface can follow does" do
      assert output("row_actions [:fine]", "") == ""
    end
  end

  defp output(table, header) do
    module = "AshA2ui.RefusalTest.Refused#{System.unique_integer([:positive])}"

    header =
      if header == "",
        do: "",
        else: "page_header do\n context :box\n title :name\n #{header}\n end"

    capture_io(:stderr, fn ->
      Code.compile_string("""
      defmodule #{module} do
        @moduledoc false
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.ParcelBox

          context :box do
            resource AshA2ui.Test.ParcelBox
            picker false
          end

          #{header}

          component :table do
            fields [:name]
            #{table}
          end
        end
      end
      """)
    end)
  end
end
