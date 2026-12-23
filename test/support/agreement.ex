defmodule AshA2ui.Test.Agreement do
  @moduledoc """
  Fixture resource for editable documents (admin catalog 3.22): an
  agreement generated from a template whose values a person checks in
  place. `:generate` takes the values as inputs (dates, a notice period, a
  renewal choice, a client, a list of sites, an amount, and the pricing
  rows), plus `origin`, an input the document never shows. `:quote` and
  `:schedule` are generic actions returning a map (`:schedule` takes a date
  and priced items, arguments only); `:draft` creates one with an
  `origin` argument. A client named "Refused" fails the
  action on the client field, and one named "Unreachable" fails it with
  no field ("Crashed" with an internal error, "Forbidden" forbidden); a row priced 13 fails on its price. Each
  key of `pending` (the values still waiting for review, as a document's
  `pending_argument` sends them) fails at its value, as a host refusing to
  generate while any waits would, unless `accept_unreviewed` (a document's
  `confirm_pending` argument) is true. The change sends the test process
  `{:accept_unreviewed, value}`, so a test sees what each submit set, and
  `{:attachments, [{name, bytes}]}`, the files `attachments` (a list of
  `Ash.Type.File`, admin catalog 3.43) brought; one named "refused.pdf"
  fails at its place in the list.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets

  alias Ash.Error.Forbidden

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id

    attribute :client, :string, public?: true, allow_nil?: false
    attribute :starts_on, :date, public?: true
    attribute :ends_on, :date, public?: true
    attribute :notice_days, :integer, public?: true

    attribute :renewal, :atom do
      public? true
      constraints one_of: [:renew, :extend, :end]
    end

    attribute :sites, {:array, :string}, public?: true, default: []
    attribute :origin, :string, public?: true
    attribute :fee, :map, public?: true
    attribute :lines, {:array, :map}, public?: true, default: []
  end

  actions do
    defaults [:read, :destroy]

    create :generate do
      accept [:client, :starts_on, :ends_on, :notice_days, :renewal, :sites, :origin, :fee]

      argument :lines, {:array, :map} do
        constraints items: [
                      fields: [
                        site: [type: :string],
                        service: [type: :string],
                        price: [type: :decimal]
                      ]
                    ]
      end

      argument :pending, {:array, :string}
      argument :accept_unreviewed, :boolean
      argument :attachments, {:array, :file}, default: []

      change fn changeset, _context ->
        lines = Ash.Changeset.get_argument(changeset, :lines) || []
        accepted = Ash.Changeset.get_argument(changeset, :accept_unreviewed)
        send(self(), {:accept_unreviewed, accepted})

        changeset =
          changeset
          |> Ash.Changeset.get_argument(:pending)
          |> List.wrap()
          |> Enum.reject(fn _key -> accepted == true end)
          |> Enum.reduce(changeset, fn key, changeset ->
            at = AshA2ui.EditableDocument.pending_error_at(key, changeset.action)
            Ash.Changeset.add_error(changeset, [message: "is pending review"] ++ at)
          end)

        files = List.wrap(Ash.Changeset.get_argument(changeset, :attachments))

        send(
          self(),
          {:attachments,
           Enum.map(files, fn file ->
             {:ok, name} = Ash.Type.File.filename(file)
             {:ok, path} = Ash.Type.File.path(file)
             {name, File.read!(path)}
           end)}
        )

        changeset =
          files
          |> Enum.with_index()
          |> Enum.reduce(changeset, fn {file, index}, changeset ->
            case Ash.Type.File.filename(file) do
              {:ok, "refused.pdf"} ->
                Ash.Changeset.add_error(changeset,
                  field: :file,
                  path: [:attachments, index],
                  message: "is not a PDF"
                )

              _other ->
                changeset
            end
          end)

        changeset =
          lines
          |> Enum.with_index()
          |> Enum.reduce(changeset, fn {line, index}, changeset ->
            price = line[:price] || line["price"]

            if price && Decimal.equal?(price, 13),
              do:
                Ash.Changeset.add_error(changeset,
                  field: :price,
                  path: [:lines, index],
                  message: "is unlucky"
                ),
              else: changeset
          end)

        changeset = Ash.Changeset.force_change_attribute(changeset, :lines, lines)

        case Ash.Changeset.get_attribute(changeset, :client) do
          "Refused" ->
            Ash.Changeset.add_error(changeset, field: :client, message: "is not a client")

          "Unreachable" ->
            Ash.Changeset.add_error(changeset, "the agreement service is unreachable")

          "Crashed" ->
            Ash.Changeset.add_error(changeset, %RuntimeError{message: "row 42 holds 9,000"})

          "Forbidden" ->
            Ash.Changeset.add_error(changeset, Forbidden.exception([]))

          _client ->
            changeset
        end
      end
    end

    create :draft do
      accept [:client]
      argument :origin, :string
      change set_attribute(:origin, arg(:origin))
    end

    action :schedule, :map do
      argument :effective_on, :date

      argument :items, {:array, :map} do
        constraints items: [
                      fields: [
                        item_id: [type: :string],
                        unit_price: [type: :decimal]
                      ]
                    ]
      end

      run fn input, _context ->
        {:ok, %{items: length(input.arguments[:items] || [])}}
      end
    end

    action :quote, :map do
      argument :client, :string, allow_nil?: false
      argument :starts_on, :date

      run fn input, _context ->
        {:ok, %{client: input.arguments.client, starts: to_string(input.arguments.starts_on)}}
      end
    end
  end
end
