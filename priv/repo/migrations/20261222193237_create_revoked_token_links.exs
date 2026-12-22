defmodule Attenuate.Repo.Migrations.CreateRevokedTokenLinks do
  use Ecto.Migration

  def change do
    create table(:revoked_token_links, primary_key: false) do
      add :jti, :string, primary_key: true

      add :revoked_by_identity_id, references(:identities, type: :uuid, on_delete: :restrict),
        null: false

      add :revocation_reason, :string, null: false

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end
  end
end
