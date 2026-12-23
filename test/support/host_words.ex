defmodule AshA2ui.Test.HostWordsUI do
  @moduledoc "Fixture surface: a list whose mark is beside its title, and an assurance whose steps have names."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.MarkedValue
    surface_id "host_words"

    field :name do
      assurance {:calc, :name_assurance}
      assurance_steps ["Read", "Parsed", "Property", "Proved", "Signed"]
    end

    field :score do
      assurance {:calc, :score_assurance}
      assurance_steps ["Read", "Parsed", "Property", "Proved", "Signed"]
    end

    component :table do
      display :rows
      fields [:name, :score]

      row_layout do
        title :name
        mark {:calc, :name_mark}
        mark_place :beside
      end
    end
  end
end

defmodule AshA2ui.Test.HostWordsMatrixUI do
  @moduledoc "Fixture surface: a matrix with the host's words for a yes and a no."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.MarkedResult
    surface_id "host_words_matrix"

    component :table, :rules do
      fields [:case_name, :candidate, :holds]
      display :matrix
      row_field :case_name
      column_field :candidate
      cell_field :holds
      cell_sign :yes_no
      cell_sign_words yes: "Holds", no: "Does not hold"
    end
  end
end
