defmodule Attenuate.Repo.Migrations.CreateObservedDelegationLinks do
  use Ecto.Migration

  def change do
    create table(:observed_delegation_links, primary_key: false) do
      add :jti, :string, primary_key: true
      # No foreign key: the parent may be a root or another delegated link.
      add :parent_jti, :string, null: false
      add :issuer_did, :string, null: false
      add :audience_did, :string, null: false
      add :caveats, :map, null: false
      add :exp, :bigint, null: false
      add :first_seen_at, :utc_datetime_usec, null: false
    end

    create index(:observed_delegation_links, [:parent_jti])
  end
end
