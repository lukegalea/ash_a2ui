defmodule AshA2ui.EditableDocument.RecordChoiceTest do
  @moduledoc """
  A value of an editable document that is a choice of records (admin
  catalog 3.24): the options read as the actor, the search, and the chosen
  value read again as the actor on every check and on the submit, so a
  record the actor cannot read is neither offered nor accepted. Set
  `UPDATE_FIXTURES=1` to rewrite the JS tests' fixture
  (`test/fixtures/editable_document/record_choice.json`).
  """

  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias AshA2ui.ActionHandler

  alias AshA2ui.Test.{
    AgreementDocumentUI,
    ChoiceService,
    ChoiceSite,
    Messages,
    SchemaHelper,
    WorkOrder,
    WorkOrderDocumentUI
  }

  @fixture "test/fixtures/editable_document/record_choice.json"

  setup do
    # Ids are fresh per test; the names are what the assertions read.
    sites = %{
      north: site!("North Tower", "Toronto", "ana"),
      harbour: site!("Harbour Point", "Halifax", "ana"),
      hidden: site!("Delisted Yard", "Ottawa", "ana", listed: false),
      other: site!("Northgate", "Montreal", "ben")
    }

    services = %{
      snow: Ash.create!(ChoiceService, %{title: "Snow removal"}, authorize?: false),
      salt: Ash.create!(ChoiceService, %{title: "Salt"}, authorize?: false)
    }

    %{sites: sites, services: services}
  end

  defp site!(name, city, owner, extra \\ []) do
    Ash.create!(
      ChoiceSite,
      Map.merge(%{name: name, city: city, owner: owner}, Map.new(extra)),
      authorize?: false
    )
  end

  defp actor(extra \\ %{}), do: Map.merge(%{name: "ana"}, extra)

  defp build(actor) do
    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(WorkOrderDocumentUI, catalog: :admin_v1, actor: actor)

    {message, surface}
  end

  defp handle(name, context, actor) do
    ActionHandler.handle(
      WorkOrderDocumentUI,
      Messages.call(name, "work_order_document", context),
      catalog: :admin_v1,
      actor: actor
    )
  end

  defp write(messages, path) do
    Enum.find_value(messages, fn
      %{"updateDataModel" => %{"path" => ^path, "value" => value}} -> value
      _other -> nil
    end)
  end

  defp labels(options), do: Enum.map(options, & &1["label"])

  defp draft(site, lines \\ []) do
    %{
      "values" => %{
        "site_id" => site,
        "note" => %{"text" => "", "state" => "empty"}
      },
      "rows" => %{
        "lines" =>
          lines
          |> Enum.with_index()
          |> Enum.map(fn {{service, price}, index} ->
            %{
              "key" => "r#{index}",
              "cells" => %{
                "service_id" => service,
                "price" => %{"text" => price, "state" => "typed"}
              }
            }
          end)
      }
    }
  end

  defp chosen(record, label), do: %{"text" => label, "value" => record.id, "state" => "typed"}

  describe "the wire" do
    test "a record choice carries its options, read as the actor, and its value's label",
         %{sites: sites, services: services} do
      {message, surface} =
        build(
          actor(%{start_site: sites.north.id, start_lines: [%{service_id: services.salt.id}]})
        )

      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

      document = surface["dataModel"]["document"]["order"]

      assert document["fields"]["site_id"] == %{
               "label" => "Site",
               "kind" => "record",
               "source" => "From the request",
               "options" => [],
               "choice" => "site_id",
               "searchable" => true
             }

      [service, price] = document["rows"]["lines"]["columns"]

      assert service == %{
               "field" => "service_id",
               "label" => "Service id",
               "kind" => "record",
               "choice" => "lines.service_id",
               "searchable" => false
             }

      assert price["kind"] == "number"
      refute Map.has_key?(price, "choice")
      refute Map.has_key?(document["fields"]["note"], "choice")

      # Only the listed sites the reader reads, by label: never ben's, never
      # the delisted one.
      assert labels(document["choices"]["site_id"]) == ["Harbour Point", "North Tower"]

      assert %{"label" => "North Tower", "value" => sites.north.id} in document["choices"][
               "site_id"
             ]

      assert labels(document["choices"]["lines.service_id"]) == ["Salt", "Snow removal"]
      refute inspect(surface) =~ "Northgate"

      draft = surface["dataModel"]["ui"]["document"]["order"]

      assert draft["values"]["site_id"] == %{
               "text" => "North Tower",
               "state" => "filled",
               "value" => sites.north.id
             }

      [line] = draft["rows"]["lines"]

      assert line["cells"]["service_id"] == %{
               "text" => "Salt",
               "state" => "typed",
               "value" => services.salt.id
             }

      component = Enum.find(surface["components"], &(&1["component"] == "editableDocument"))

      assert component["searchAction"] == %{
               "action" => "option_search",
               "context" => %{"document" => "order"}
             }

      assert component["noOptionsLabel"] == "No matches"
    end

    test "a starting value the reader cannot read starts as no value", %{sites: sites} do
      {_message, surface} = build(actor(%{start_site: sites.other.id}))

      assert surface["dataModel"]["ui"]["document"]["order"]["values"]["site_id"] == %{
               "text" => "",
               "state" => "missing"
             }

      refute inspect(surface) =~ "Northgate"
    end

    test "a document without record choices carries none of their keys" do
      [%{"createSurface" => surface}] =
        AshA2ui.Info.build_surface(AgreementDocumentUI, catalog: :admin_v1, authorize?: false)

      component = Enum.find(surface["components"], &(&1["component"] == "editableDocument"))
      refute Map.has_key?(component, "searchAction")
      refute Map.has_key?(component, "noOptionsLabel")
      refute Map.has_key?(surface["dataModel"]["document"]["agreement"], "choices")
    end

    test "the fixture the JS tests draw is the encoder's output",
         %{sites: sites, services: services} do
      {_message, surface} =
        build(
          actor(%{start_site: sites.north.id, start_lines: [%{service_id: services.salt.id}]})
        )

      # Ids change per run: the fixture holds stable stand-ins.
      ids = %{
        sites.north.id => "site-north",
        sites.harbour.id => "site-harbour",
        services.snow.id => "service-snow",
        services.salt.id => "service-salt"
      }

      fixture = %{
        "component" => Enum.find(surface["components"], &(&1["component"] == "editableDocument")),
        "dataModel" =>
          Map.take(surface["dataModel"], ["document", "ui"])
          |> update_in(["ui"], &Map.take(&1, ["document", "document_check"]))
      }

      encoded =
        Enum.reduce(ids, Jason.encode!(fixture, pretty: true), fn {id, stand_in}, json ->
          String.replace(json, id, stand_in)
        end)

      if System.get_env("UPDATE_FIXTURES"), do: File.write!(@fixture, encoded)
      assert Jason.decode!(File.read!(@fixture)) == Jason.decode!(encoded)
    end
  end

  describe "option_search" do
    test "searches the options as the reader, over the declared attributes", %{sites: sites} do
      context = %{"document" => "order", "field" => "site_id", "search" => "north"}
      assert {:ok, messages} = handle("option_search", context, actor())

      # ben's "Northgate" matches the text but is not the reader's.
      assert write(messages, "/document/order/choices/site_id") == [
               %{"label" => "North Tower", "value" => sites.north.id}
             ]

      context = %{"document" => "order", "field" => "site_id", "search" => "halifax"}
      assert {:ok, messages} = handle("option_search", context, actor())
      assert labels(write(messages, "/document/order/choices/site_id")) == ["Harbour Point"]

      # Another reader gets their own.
      context = %{"document" => "order", "field" => "site_id", "search" => "north"}
      assert {:ok, messages} = handle("option_search", context, %{name: "ben"})
      assert labels(write(messages, "/document/order/choices/site_id")) == ["Northgate"]
    end

    test "a choice without option_search, or no choice, is refused" do
      for field <- ["lines.service_id", "note", "nope", nil] do
        context = %{"document" => "order", "field" => field, "search" => "s"}
        assert {:error, messages} = handle("option_search", context, actor())
        assert inspect(messages) =~ "is not a searchable record choice"
      end

      context = %{"document" => "nope", "field" => "site_id", "search" => "s"}
      assert {:error, messages} = handle("option_search", context, actor())
      assert inspect(messages) =~ ~s(names no editable document)
    end
  end

  describe "document_check" do
    test "a chosen record the reader reads passes; one they cannot read is refused",
         %{sites: sites, services: services} do
      draft =
        draft(chosen(sites.harbour, "Harbour Point"), [
          {chosen(services.snow, "Snow removal"), "100"},
          {chosen(services.salt, "Salt"), "50.50"}
        ])

      assert {:ok, messages} =
               handle("document_check", %{"document" => "order", "draft" => draft}, actor())

      check = write(messages, "/ui/document_check/order")
      assert check["errors"] == %{}
      assert check["rowErrors"] == %{}
      assert check["totals"] == %{"lines" => "150.50"}

      # ben's site, its id sent by a browser that never was offered it, and
      # a delisted one the read action leaves out.
      for site <- [sites.other, sites.hidden] do
        draft = draft(chosen(site, "Whatever"))

        assert {:ok, messages} =
                 handle("document_check", %{"document" => "order", "draft" => draft}, actor())

        assert write(messages, "/ui/document_check/order")["errors"] == %{
                 "site_id" => "is not one you can choose"
               }
      end
    end

    test "a text with no chosen record, or an id no record holds, is refused" do
      cases = [
        {%{"text" => "North Tower", "state" => "typed"}, "must be picked from the list"},
        {%{"text" => "X", "value" => Ecto.UUID.generate(), "state" => "typed"},
         "is not one you can choose"},
        {%{"text" => "X", "value" => "not-a-uuid", "state" => "typed"},
         "is not one you can choose"}
      ]

      for {cell, message} <- cases do
        draft = draft(cell)

        assert {:ok, messages} =
                 handle("document_check", %{"document" => "order", "draft" => draft}, actor())

        assert write(messages, "/ui/document_check/order")["errors"] == %{"site_id" => message}
      end

      # An empty value is no value: whether it is required is the action's.
      draft = draft(%{"text" => "", "state" => "empty"})

      assert {:ok, messages} =
               handle("document_check", %{"document" => "order", "draft" => draft}, actor())

      assert write(messages, "/ui/document_check/order")["errors"] == %{}
    end
  end

  describe "document_submit" do
    test "runs the action with the chosen records' values", %{sites: sites, services: services} do
      draft = draft(chosen(sites.north, "North Tower"), [{chosen(services.snow, "S"), "4,800"}])

      assert {:ok, messages} =
               handle("document_submit", %{"document" => "order", "draft" => draft}, actor())

      id = write(messages, "/ui/feedback")["result"]["id"]
      order = Ash.get!(WorkOrder, id, authorize?: false)
      assert order.site_id == sites.north.id
      assert [%{service_id: service_id, price: price}] = order.lines
      assert service_id == services.snow.id
      assert Decimal.equal?(price, 4800)
    end

    test "a record the reader cannot read refuses the submit and writes nothing",
         %{sites: sites, services: services} do
      before = length(Ash.read!(WorkOrder, authorize?: false))
      draft = draft(chosen(sites.other, "Northgate"), [{chosen(services.snow, "S"), "1"}])

      assert {:error, messages} =
               handle("document_submit", %{"document" => "order", "draft" => draft}, actor())

      assert write(messages, "/ui/document_check/order")["errors"] == %{
               "site_id" => "is not one you can choose"
             }

      assert length(Ash.read!(WorkOrder, authorize?: false)) == before

      # The same draft is the owner's to submit.
      assert {:ok, _messages} =
               handle("document_submit", %{"document" => "order", "draft" => draft}, %{
                 name: "ben"
               })
    end
  end

  describe "the DSL" do
    defp compile_ui(body) do
      name = "AshA2ui.EditableDocument.RecordChoiceTest.Ui#{System.unique_integer([:positive])}"

      capture_io(:stderr, fn ->
        try do
          Code.compile_string("""
          defmodule #{name} do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Agreement

              editable_document :agreement do
                source AshA2ui.Test.AgreementDocument
                action :generate
                fields [:client, :sites]
          #{body}
              end
            end
          end
          """)
        rescue
          error -> IO.puts(:stderr, Exception.message(error))
        end
      end)
    end

    defp choice(name, opts \\ "") do
      """
      record_choice #{inspect(name)} do
        resource AshA2ui.Test.ChoiceSite
        #{opts}
      end
      """
    end

    test "rejects unsound record choices" do
      cases = [
        {choice(:starts_on), ~r/record_choice :starts_on is no field of it/},
        {choice(:client) <> choice(:client), ~r/:client has two record_choice entities/},
        {choice(:sites), ~r/record_choice :sites fills a list input/},
        {choice(:client, "read_action :create"),
         ~r/:create is not a read action of AshA2ui.Test.ChoiceSite/},
        {choice(:client, "option_label :missing"),
         ~r/option_label :missing must be a public attribute/},
        {choice(:client, "option_search [:rank]"),
         ~r/option_search entry :rank on record_choice :client must be a string-typed/},
        {"""
         record_choice :client do
           resource AshA2ui.Test.AgreementDocument
         end
         """, ~r/AgreementDocument is not an Ash resource/},
        {"""
         rows :lines do
           columns [:site, :price]
           #{choice(:service)}
         end
         """, ~r/rows :lines: record_choice :service is no column of it/},
        {"""
         rows :lines do
           columns [:site, :price]
           kinds site: :text
           #{choice(:site)}
         end
         """, ~r/:site has both a kinds entry and a record_choice/}
      ]

      for {body, expected} <- cases do
        assert compile_ui(body) =~ expected, "expected #{inspect(expected)} for:\n#{body}"
      end
    end

    test "a sound record choice compiles, on a field and on a column" do
      assert compile_ui("""
             #{choice(:client, "read_action :listed\noption_search [:name, :city]")}
             rows :lines do
               columns [:site, :price]
               #{choice(:site)}
             end
             """) == ""
    end
  end
end
