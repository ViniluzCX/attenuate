defmodule Attenuate.Repo.Migrations.AddVerifiedChainToAuthorizationDecisions do
  use Ecto.Migration

  def change do
    alter table(:authorization_decisions) do
      # The verified links from the root to the leaf. Null unless the chain was
      # authenticated, and in decisions recorded before this column.
      add :verified_chain, :map
    end
  end
end
