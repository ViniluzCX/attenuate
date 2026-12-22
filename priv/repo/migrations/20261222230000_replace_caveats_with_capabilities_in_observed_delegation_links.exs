defmodule Attenuate.Repo.Migrations.ReplaceCaveatsWithCapabilitiesInObservedDelegationLinks do
  use Ecto.Migration

  # The table is empty, so there is nothing to convert.
  def change do
    alter table(:observed_delegation_links) do
      remove :caveats, :map, null: false
      add :capabilities, :map, null: false
    end
  end
end
