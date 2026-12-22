defmodule Attenuate.Repo.Migrations.CreateIdentitySigningKeys do
  use Ecto.Migration

  def change do
    create table(:identity_signing_keys, primary_key: false) do
      add :id, :uuid, primary_key: true, default: fragment("generate_ulid()")
      add :identity_id, references(:identities, type: :uuid, on_delete: :restrict), null: false
      add :kid, :string, null: false
      add :public_key, :binary, null: false
      add :key_status, :string, null: false, default: "active"

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create unique_index(:identity_signing_keys, [:kid])
    create index(:identity_signing_keys, [:identity_id])

    create constraint(:identity_signing_keys, :key_status_must_be_known,
             check: "key_status IN ('active', 'rotated', 'revoked')"
           )

    create constraint(:identity_signing_keys, :public_key_must_have_32_bytes,
             check: "octet_length(public_key) = 32"
           )
  end
end
