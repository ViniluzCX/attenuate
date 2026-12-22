defmodule Attenuate.Repo.Migrations.CreateIssuedRootTokens do
  use Ecto.Migration

  def change do
    create table(:issued_root_tokens, primary_key: false) do
      add :jti, :string, primary_key: true
      add :issuer_id, references(:identities, type: :uuid, on_delete: :restrict), null: false
      add :audience_id, references(:identities, type: :uuid, on_delete: :restrict), null: false
      add :capabilities, :map, null: false
      # Unix seconds, as in the token.
      add :nbf, :bigint, null: false
      add :exp, :bigint, null: false

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:issued_root_tokens, [:issuer_id])
    create index(:issued_root_tokens, [:audience_id])
  end
end
