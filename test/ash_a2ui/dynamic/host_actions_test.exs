defmodule AshA2ui.Dynamic.HostActionsTest do
  @moduledoc """
  The host's word on the actions of a composed surface (`actions_from:`). A spec is
  untrusted input: it cannot say that an action asks first or is red, and it cannot take
  that away from one the host says it of.
  """

  # Not async: it writes the shared (public ETS) host-words account table.
  use ExUnit.Case, async: false

  import AshA2ui.Test.SchemaHelper

  alias Ash.DataLayer.Ets
  alias AshA2ui.{Dynamic, Info}
  alias AshA2ui.Dynamic.{Error, Importer}
  alias AshA2ui.Test.HostWord
  alias AshA2ui.Test.HostWord.{Account, AccountUI, LaxUI, Steward, StewardUI}
  alias AshA2ui.Test.{Messages, Surface}
  alias Spark.Dsl.Extension

  @host [allowlist: Dynamic.allowlist([Account, Steward]), surface_id: "s"]

  setup do
    on_exit(fn -> for resource <- [Account, Steward], do: Ets.stop(resource) end)
    %{account: Ash.create!(Account, %{name: "Ana"}, authorize?: false)}
  end

  defp spec(more \\ %{}) do
    Map.merge(
      %{
        "resource" => "Account",
        "components" => [
          %{"kind" => "table", "fields" => ["name", "state"], "row_actions" => ["archive"]}
        ]
      },
      more
    )
  end

  defp offering(names, more \\ %{}) do
    more
    |> spec()
    |> put_in(["components", Access.at(0), "row_actions"], names)
  end

  defp in_header(acts, more \\ %{}) do
    Map.merge(
      %{
        "resource" => "Account",
        "contexts" => [%{"name" => "account", "resource" => "Account", "picker" => false}],
        "components" => [%{"kind" => "detail", "context" => "account", "fields" => ["state"]}],
        "page_header" => %{"context" => "account", "title" => "name", "actions" => acts}
      },
      more
    )
  end

  defp resolve(spec, opts),
    do: Dynamic.resolve(spec, Keyword.merge(@host ++ [actions_from: AccountUI], opts))

  defp resolve!(spec, opts \\ []) do
    assert {:ok, surface} = resolve(spec, opts)
    surface
  end

  defp refused(spec, opts \\ []) do
    assert {:error, errors} = resolve(spec, opts)
    Enum.map(errors, &{&1.path, &1.message})
  end

  defp row_actions(source, opts \\ []) do
    opts = Keyword.merge([catalog: :admin_v1, authorize?: false], opts)

    messages =
      if is_atom(source),
        do: Info.build_surface(source, opts),
        else: Dynamic.build_surface(source, opts)

    assert_valid_agent_messages(messages, catalogs: admin_catalogs())

    grid = messages |> Surface.components() |> Enum.find(&(&1["component"] == "dataGrid"))
    Map.new(grid["rowActions"], &{&1["context"]["action"] || &1["action"], &1})
  end

  describe "an action that the host's surface declares" do
    test "asks first and is drawn as on that surface" do
      every = ~w(greet archive close refuse hand_over sync destroy)
      composed = every |> offering() |> resolve!() |> row_actions()
      declared = row_actions(AccountUI)

      for name <- every do
        # Its key is of the host's own page.
        expected = declared[name] |> Map.delete("key") |> contexts()
        assert {name, contexts(composed[name])} == {name, expected}
      end

      assert %{"destructive" => true, "tone" => "danger", "label" => "Archive account"} =
               composed["archive"]

      assert composed["close"]["effects"]["title"] == "Close this record?"
      refute Map.has_key?(composed["archive"], "key")
    end

    # The declared surface has a context that the composed one does not.
    defp contexts(entry), do: update_in(entry, ["context"], &Map.delete(&1, "contexts"))

    test "is not drawn so without `actions_from`, as before" do
      composed = row_actions(resolve!(spec(), actions_from: nil))
      assert composed["archive"]["label"] == "Archive"
      refute Map.has_key?(composed["archive"], "destructive")
      refute Map.has_key?(composed["archive"], "tone")
    end

    test "keeps the conditions, which the server enforces", %{account: account} do
      surface = resolve!(spec())
      invoke = Messages.call("invoke", "s", %{"action" => "archive", "recordId" => account.id})

      assert {:ok, _messages} = Dynamic.handle_action(surface, invoke, authorize?: false)
      assert %{state: :archived} = Ash.get!(Account, account.id, authorize?: false)
      assert {:error, _messages} = Dynamic.handle_action(surface, invoke, authorize?: false)
    end

    test "keeps the delegate, which needs no :via_allowlist" do
      entities = Extension.get_entities(resolve!(offering(["sync"])).dsl_state, [:a2ui])

      assert %{via: {HostWord, :sync, ["host"]}} =
               Enum.find(entities, &is_struct(&1, AshA2ui.Action))
    end

    test "has the words of its prompt" do
      words = prompt_words(offering(["refuse", "hand_over"]))
      assert words =~ "Reason, which the holder reads"
      assert words =~ "New steward"

      # Also where the spec shows the same field in its own way.
      shown = %{"name" => "steward_id", "note" => "Since spring"}
      spec = offering(["hand_over"], %{"fields" => [shown]})
      assert prompt_words(spec) =~ "New steward"

      assert %{note: "Since spring", label: "New steward", option_label: :name} =
               Enum.find(Info.fields(resolve!(spec).dsl_state), &(&1.name == :steward_id))
    end

    defp prompt_words(spec) do
      for(
        %{"id" => "row_action_" <> _} = component <-
          spec |> resolve!() |> Dynamic.build_surface(authorize?: false) |> Surface.components(),
        key <- ["label", "text"],
        is_binary(component[key]),
        do: component[key]
      )
      |> Enum.join("\n")
    end

    test "refreshes the tables that the spec says, as the host's are of its own page" do
      entry = %{"name" => "archive", "refreshes" => ["table"]}
      surface = resolve!(spec(%{"actions" => [entry]}))
      assert [%{refreshes: [:table], tone: :danger}] = Info.action_settings(surface.dsl_state)
      assert [%{refreshes: nil}] = Info.action_settings(resolve!(spec()).dsl_state)
    end
  end

  describe "a spec cannot take the host's word away" do
    test "by saying it itself, whatever it says" do
      for {key, value} <- [
            {"confirm", nil},
            {"confirm", "destructive"},
            {"tone", nil},
            {"tone", "danger"},
            {"effects", "close_effects"},
            {"prompt_options", []},
            {"key", "x"},
            {"actions_from", "LaxUI"}
          ],
          from <- [AccountUI, nil] do
        entry = %{"name" => "archive", key => value}

        assert [{path, "unknown key" <> _why}] =
                 refused(spec(%{"actions" => [entry]}), actions_from: from)

        assert path == "actions[0].#{key}"
      end
    end

    test "by words of its own" do
      for {key, value} <- [
            {"label", "Refresh"},
            {"icon", "check"},
            {"prompt_title", "Nothing happens"},
            {"prompt_fields", ["name"]},
            {"visible_when", %{"state" => "archived"}}
          ] do
        entry = %{"name" => "archive", key => value}
        assert [{path, message}] = refused(spec(%{"actions" => [entry]}))
        assert path == "actions[0].#{key}"
        assert message =~ "the host's surface has the word on :archive"
      end

      via = %{
        "name" => "archive",
        "via" => %{"mfa" => "#{inspect(HostWord)}.sync/2", "args" => [1]}
      }

      assert [{"actions[0].via", _message}] =
               refused(spec(%{"actions" => [via]}), via_allowlist: [HostWord])
    end

    test "by words for an action that the host's surface offers without any" do
      entry = %{"name" => "greet", "label" => "Archive"}

      assert [{"actions[0].label", message}] =
               refused(offering(["greet"], %{"actions" => [entry]}))

      assert message =~ "leave `label` out"
    end

    test "by other words for what its prompt asks" do
      refused = fn action, field -> refused(offering([action], %{"fields" => [field]})) end

      assert [{"fields[0].label", message}] =
               refused.("hand_over", %{"name" => "steward_id", "label" => "Nickname"})

      assert message =~ ~s(or give it as "New steward")

      # It has words for the first, and is silent on what a spec says of the second.
      assert [{"fields[0]", _}] = refused.("refuse", %{"name" => "reason", "label" => "Nickname"})

      assert [{"fields[0].option_label", _}] =
               refused.("hand_over", %{"name" => "steward_id", "option_label" => "id"})
    end

    test "by a button on a field that the spec does not list" do
      spec =
        spec(%{
          "components" => [%{"kind" => "table"}],
          "fields" => [%{"name" => "state", "field_action" => "archive"}]
        })

      assert [{"fields[0].field_action", _}] = refused(spec)
    end

    test "by a second entry for the action" do
      entries = [%{"name" => "archive"}, %{"name" => "archive", "refreshes" => []}]
      assert [{"actions[1]", message}] = refused(spec(%{"actions" => entries}))
      assert message == ":archive has an entry already"
    end

    test "by another name for its button" do
      act = %{"name" => "open_file", "run" => "close", "label" => "Open file"}

      assert [{"page_header.actions[0].label", _}] = refused(in_header([act]))

      assert [{"page_header.actions[0].title", _}] =
               refused(in_header([act |> Map.delete("label") |> Map.put("title", "Harmless")]))

      # Under another name, and with the host's words and its tone.
      surface = resolve!(in_header([Map.delete(act, "label")]))
      assert %{"label" => "Close", "tone" => "danger", "effects" => %{}} = header_button(surface)
    end

    defp header_button(surface) do
      messages = Dynamic.build_surface(surface, catalog: :admin_v1, authorize?: false)
      assert_valid_agent_messages(messages, catalogs: admin_catalogs())
      page = messages |> Surface.components() |> Enum.find(&(&1["component"] == "entityPage"))
      hd(page["header"]["actions"])
    end

    test "by a place where its button does not ask" do
      for {name, what} <- [
            {"archive", "`confirm`"},
            {"sync", "`via`"}
          ] do
        assert [{"page_header.actions[0].run", message}] =
                 refused(in_header([%{"name" => name, "run" => name}]))

        assert message =~ "declares #{what} for :#{name}, which a button of the page header"
        assert message =~ "`row_actions`"
      end

      # Also where a row offers it as well, and beside a field.
      both =
        in_header([%{"name" => "archive", "run" => "archive"}])
        |> update_in(["components"], &(&1 ++ spec()["components"]))

      assert [{"page_header.actions[0].run", _}] = refused(both)

      field = %{"name" => "state", "field_action" => "close"}
      assert [{"fields[0].field_action", message}] = refused(spec(%{"fields" => [field]}))
      assert message =~ "`effects` for :close, which the button beside a field"

      form = %{"kind" => "form", "fields" => ["name"], "update_action" => "archive"}
      paths = for {path, _} <- refused(spec(%{"components" => [form]})), do: path
      assert "components[0]" in paths
    end

    test "by a button of the page header on a context of another resource, whose prompt it cannot read" do
      spec = %{
        "resource" => "Steward",
        "contexts" => [%{"name" => "account", "resource" => "Account", "picker" => false}],
        "components" => [%{"kind" => "detail", "context" => "account", "fields" => ["state"]}],
        "page_header" => %{
          "context" => "account",
          "title" => "name",
          "actions" => [%{"name" => "refuse", "run" => "refuse"}]
        }
      }

      assert [{"page_header.actions[0].run", message}] =
               refused(spec, actions_from: [AccountUI, StewardUI])

      assert message =~
               "declares `prompt_fields` for :refuse, which a button of the page header on a " <>
                 "context of another resource does not carry"
    end

    test "by another surface of the host, which a spec has no key to name" do
      assert [{"actions_from", "unknown spec key" <> _}] =
               refused(spec(%{"actions_from" => "LaxUI"}))

      entry = %{"name" => "archive", "surface" => "accounts_lax"}
      assert [{"actions[0].surface", _}] = refused(spec(%{"actions" => [entry]}))
    end

    test "by an action of another resource with the same name" do
      stewards = %{"name" => "steward", "resource" => "Steward", "picker" => false}

      two =
        spec(%{
          "contexts" => [stewards],
          "page_header" => %{
            "context" => "steward",
            "title" => "name",
            "actions" => [%{"name" => "archive", "run" => "archive"}]
          }
        })

      # The host named no surface of stewards.
      {_path, message} = List.keyfind(refused(two), "page_header.actions[0].run", 0)
      assert message =~ "They offer no action of that resource"

      # It did, and the name would have one word for both.
      errors = refused(two, actions_from: [AccountUI, StewardUI])
      assert Enum.all?(errors, fn {_path, message} -> message =~ "only one thing of it" end)
    end

    test "by a recipe or a stored spec" do
      spec = spec(%{"actions" => [%{"name" => "archive", "tone" => nil}]})

      assert {:error, [%Error{path: "actions[0].tone"}]} =
               spec
               |> Dynamic.serialize()
               |> Dynamic.deserialize(@host ++ [actions_from: AccountUI])

      {:ok, surface} =
        spec() |> Dynamic.serialize() |> Dynamic.deserialize(@host ++ [actions_from: AccountUI])

      assert %{"destructive" => true} = row_actions(surface)["archive"]
    end
  end

  # 3.91: a composed header's button asks for its action's `prompt_fields` as a declared one does.
  describe "a button of a composed page header whose action asks for fields" do
    test "asks for them in the host's prompt, and its own envelope carries no values", %{
      account: account
    } do
      surface = resolve!(in_header([%{"name" => "refuse", "run" => "refuse"}]))
      button = header_button(surface)

      refute Map.has_key?(button["action"]["context"], "values")
      assert button["prompt"]["title"] == "Why is it refused?"
      assert button["prompt"]["open"]["context"]["place"] == "page_header"

      assert button["prompt"]["confirm"]["context"]["values"] == %{
               "@path" => "/prompt/values/refuse"
             }

      context = %{
        "action" => "refuse",
        "place" => "page_header",
        "recordId" => account.id,
        "contexts" => %{"account" => %{"value" => account.id}}
      }

      call = fn name, context ->
        Dynamic.handle_action(surface, Messages.call(name, "s", context), authorize?: false)
      end

      assert {:ok, messages} = call.("prompt", context)

      assert Enum.any?(
               messages,
               &match?(
                 %{
                   "updateDataModel" => %{
                     "path" => "/prompt/values/refuse",
                     "value" => %{"reason" => ""}
                   }
                 },
                 &1
               )
             )

      # Without its values, as a renderer that does not know the prompt sends it: refused.
      assert {:error, _messages} = call.("page_action", context)

      assert {:ok, _messages} =
               call.("page_action", Map.put(context, "values", %{"reason" => "Duplicate"}))
    end
  end

  describe "an action that the host's surface does not offer" do
    test "is refused wherever it is offered, and what is offered is listed" do
      assert [{"components[0].row_actions", message}] = refused(offering(["wipe"]))
      assert message =~ "do not offer :wipe of AshA2ui.Test.HostWord.Account"
      assert message =~ ":archive, :close, :destroy, :greet, :hand_over, :refuse, :sync"

      assert [{"page_header.actions[0].run", _}] =
               refused(in_header([%{"name" => "wipe", "run" => "wipe"}]))

      form = %{"kind" => "form", "fields" => ["name"], "update_action" => "rename"}
      assert [{"components[0]", _} | _] = refused(spec(%{"components" => [form]}))
    end

    test "is drawn as before without `actions_from`" do
      assert row_actions(resolve!(offering(["wipe"]), actions_from: nil))["wipe"]
    end
  end

  describe "the surfaces the host names" do
    test "are asked in order, and one that has a word comes before one that has none" do
      for from <- [[LaxUI, AccountUI], [AccountUI, LaxUI]] do
        composed =
          ["archive", "wipe"] |> offering() |> resolve!(actions_from: from) |> row_actions()

        assert %{"destructive" => true, "tone" => "danger"} = composed["archive"]
        assert %{"label" => "Wipe"} = composed["wipe"]
      end
    end

    test "are surfaces, which is for the host to get right" do
      for module <- [Account, String, NoSuchModule] do
        assert_raise ArgumentError, ~r/declares no AshA2ui surface/, fn ->
          resolve(spec(), actions_from: module)
        end
      end
    end
  end

  describe "the life of a spec" do
    test "an imported one says what the host does, and resolves" do
      {:ok, spec, rejections} = Importer.import(AccountUI)
      assert {"actions[0].confirm", "confirm"} in Enum.map(rejections, &{&1.path, &1.feature})

      spec = Map.delete(spec, "page_header")
      opts = [via_allowlist: [HostWord], imported?: true]
      composed = spec |> resolve!(opts) |> row_actions()
      declared = row_actions(AccountUI)

      for {name, entry} <- declared,
          do: assert({name, composed[name]} == {name, Map.delete(entry, "key")})
    end

    test "a promoted one has the host's word in its source" do
      names = ~w(greet archive close refuse hand_over sync)

      surface =
        resolve!(
          offering(names, %{
            "actions" => [%{"name" => "archive", "refreshes" => []}],
            "fields" => [%{"name" => "steward_id", "note" => "Since spring"}]
          })
        )

      module = Module.concat(__MODULE__, Promoted)

      # Of a resolved surface the host's word is kept, named again or not.
      for {given, opts} <- [{surface, []}, {surface.spec, [actions_from: AccountUI]}] do
        {:ok, source} =
          Dynamic.to_dsl_source(given, [module: module, allowlist: @host[:allowlist]] ++ opts)

        assert source =~ "confirm :destructive"
        assert source =~ "prompt_options :steward_id do"
        assert source =~ ~s(note "Since spring")
        [{^module, _binary}] = Code.compile_string(source)
        assert row_actions(module) == row_actions(surface)

        :code.purge(module)
        :code.delete(module)
      end
    end
  end
end
