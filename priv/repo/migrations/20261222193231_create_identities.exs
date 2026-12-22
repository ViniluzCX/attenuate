defmodule Attenuate.Repo.Migrations.CreateIdentities do
  use Ecto.Migration

  def change do
    create table(:identities, primary_key: false) do
      add :id, :uuid, primary_key: true, default: fragment("generate_ulid()")
      add :did, :string, null: false
      add :display_name, :string, null: false
      add :identity_type, :string, null: false

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create unique_index(:identities, [:did])

    create constraint(:identities, :identity_type_must_be_known,
             check: "identity_type IN ('issuer', 'user', 'service')"
           )
  end
end
