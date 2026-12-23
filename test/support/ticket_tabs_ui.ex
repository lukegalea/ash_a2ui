defmodule AshA2ui.Test.TicketTabsUI do
  @moduledoc """
  Standalone UI fixture for presets drawn as tabs with their counts
  (`preset_display :tabs`, `preset_counts true`): open tickets, the reader's
  own and closed ones, with search and a priority filter.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.TabTicket
    surface_id "ticket_tabs"

    query :default do
      search_fields [:title]
      sortable [:title]
      filters [:priority]
      default_sort title: :asc
      default_preset :open
      preset_counts true
      preset_display :tabs

      preset :open do
        filter status: :open
      end

      preset :mine do
        read_action :mine
      end

      preset :closed do
        filter status: :closed
      end
    end

    component :table do
      fields [:title, :status, :priority]
      query :default
    end
  end
end

defmodule AshA2ui.Test.TicketPickerUI do
  @moduledoc """
  `AshA2ui.Test.TicketTabsUI` with the presets in the picker, with their
  counts, and an "All" option (no `default_preset`).
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.TabTicket
    surface_id "ticket_picker"

    query :default do
      search_fields [:title]
      sortable [:title]
      default_sort title: :asc
      preset_counts true

      preset :open do
        filter status: :open
      end

      preset :closed do
        filter status: :closed
      end
    end

    component :table do
      fields [:title, :status, :priority]
      query :default
    end
  end
end

defmodule AshA2ui.Test.TicketTablesUI do
  @moduledoc """
  Two tables of tickets on one surface: `:tickets` with its presets as tabs
  and their counts, `:all_tickets` without a query. Each table's query state
  is at `/query/<table>` and its components carry the table's suffix.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.TabTicket
    surface_id "ticket_tables"

    query :default do
      search_fields [:title]
      sortable [:title]
      default_sort title: :asc
      default_preset :open
      preset_counts true
      preset_display :tabs

      preset :open do
        filter status: :open
      end

      preset :closed do
        filter status: :closed
      end
    end

    component :table, :tickets do
      fields [:title, :status]
      query :default
    end

    component :table, :all_tickets do
      fields [:title, :status]
    end
  end
end

defmodule AshA2ui.Test.TicketAutoTabsUI do
  @moduledoc """
  Tabs on a query that applies on change and has a search box: its hidden
  Apply button applies a chosen tab, so the tabs carry no action.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.TabTicket
    surface_id "ticket_auto_tabs"

    query :default do
      search_fields [:title]
      sortable [:title]
      default_preset :open
      apply_on_change true
      preset_display :tabs

      preset :open do
        filter status: :open
      end

      preset :closed do
        filter status: :closed
      end
    end

    component :table do
      fields [:title, :status]
      query :default
    end
  end
end

defmodule AshA2ui.Test.VisitTimelineTabsUI do
  @moduledoc """
  A timeline whose query asks for tabs and counts: the admin catalog draws a
  timeline with basic components, so the presets stay in a picker, with the
  counts.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.TableDisplays.Visit
    surface_id "visit_timeline_tabs"

    query :history do
      sortable [:summary, :seen_at]
      default_preset :every_visit
      preset_counts true
      preset_display :tabs

      preset :every_visit do
        read_action :read
      end

      preset :without_note do
        filter note: nil
      end
    end

    component :table, :history do
      fields [:summary, :seen_at]
      display :timeline
      date_field :seen_at
      query :history
    end
  end
end

defmodule AshA2ui.Test.Calendar.CountedPresetUI do
  @moduledoc """
  `AshA2ui.Test.Calendar.PresetUI` with its presets counted: `:booked`
  moves the window to the month holding tomorrow (`calendar_anchor 1`),
  `:confirmed` is a plain filter.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Calendar.Event
    surface_id "calendar_counted_presets"

    query :schedule do
      page_size 10
      preset_counts true

      preset :booked do
        filter status: :booked
        calendar_anchor 1
      end

      preset :confirmed do
        filter status: :confirmed
      end
    end

    component :table, :schedule do
      fields [:title, :status, :starts_on]
      display :calendar
      date_field :starts_on
      granularity :month
      query :schedule
    end
  end
end

defmodule AshA2ui.Test.TicketNamedTabsUI do
  @moduledoc """
  `AshA2ui.Test.TicketTabsUI` with each preset naming the table
  (`table_label`): the table's name follows the chosen tab.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.TabTicket
    surface_id "ticket_named_tabs"

    query :default do
      search_fields [:title]
      sortable [:title]
      default_sort title: :asc
      default_preset :open
      preset_display :tabs

      preset :open do
        filter status: :open
        table_label "Open tickets"
      end

      preset :closed do
        filter status: :closed
        table_label "Closed tickets"
      end
    end

    component :table do
      fields [:title, :status]
      query :default
    end
  end
end

defmodule AshA2ui.Test.TicketNamedTablesUI do
  @moduledoc """
  Two tables on one surface: `:tickets`, whose presets name it, and
  `:all_tickets` without a query. The name of `:tickets` is at
  `/query/tickets/tableLabel`.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.TabTicket
    surface_id "ticket_named_tables"

    query :default do
      sortable [:title]
      default_sort title: :asc
      default_preset :open

      preset :open do
        filter status: :open
        table_label "Open tickets"
      end

      preset :closed do
        filter status: :closed
        table_label "Closed tickets"
      end
    end

    component :table, :tickets do
      fields [:title, :status]
      query :default
    end

    component :table, :all_tickets do
      fields [:title, :status]
    end
  end
end

defmodule AshA2ui.Test.TicketPartlyNamedTabsUI do
  @moduledoc """
  Tabs where only `:closed` names the table: under `:open` (and "All", with
  no `default_preset`) the table keeps its own name.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.TabTicket
    surface_id "ticket_partly_named_tabs"

    query :default do
      sortable [:title]
      default_sort title: :asc
      preset_display :tabs

      preset :open do
        filter status: :open
      end

      preset :closed do
        filter status: :closed
        table_label "Closed tickets"
      end
    end

    component :table do
      fields [:title, :status]
      query :default
    end
  end
end

defmodule AshA2ui.Test.TicketNamedNoDefaultUI do
  @moduledoc """
  Every preset names the table, but there is no `default_preset`: the "All"
  state has no name, so the basic heading keeps its literal.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.TabTicket
    surface_id "ticket_named_no_default"

    query :default do
      sortable [:title]
      default_sort title: :asc

      preset :open do
        filter status: :open
        table_label "Open tickets"
      end

      preset :closed do
        filter status: :closed
        table_label "Closed tickets"
      end
    end

    component :table do
      fields [:title, :status]
      query :default
    end
  end
end
