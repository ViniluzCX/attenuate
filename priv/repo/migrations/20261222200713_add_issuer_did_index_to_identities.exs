defmodule Attenuate.Repo.Migrations.AddIssuerDidIndexToIdentities do
  use Ecto.Migration

  def change do
    create index(:identities, [:did],
             where: "identity_type = 'issuer'",
             name: :identities_issuer_did_index
           )
  end
end
