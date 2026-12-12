defmodule Learning.DataCase do
  @moduledoc false

  use ExUnit.CaseTemplate
  alias Ecto.Adapters.SQL.Sandbox

  using do
    quote do
      alias Learning.Repo
      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import ExUnit.Case
    end
  end

  setup tags do
    _pid = Sandbox.checkout(Learning.Repo)

    unless tags[:async] do
      Sandbox.mode(Learning.Repo, {:shared, self()})
    end

    :ok
  end
end
