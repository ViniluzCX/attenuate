defmodule Attenuate.Repo.Migrations.AddResultIndexToAuthorizationDecisions do
  use Ecto.Migration

  # The dashboard pages one result by `id`, which this index serves in order.
  def change do
    create index(:authorization_decisions, [:authorization_result, :id])
  end
end
