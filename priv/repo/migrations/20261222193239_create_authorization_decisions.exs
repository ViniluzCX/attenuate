defmodule Attenuate.Repo.Migrations.CreateAuthorizationDecisions do
  use Ecto.Migration

  def change do
    create table(:authorization_decisions, primary_key: false) do
      add :id, :uuid, primary_key: true, default: fragment("generate_ulid()")
      # SHA-256 of the leaf token, in hex.
      add :chain_hash, :string, null: false
      # Null when the token cannot be read.
      add :leaf_jti, :string
      add :requested_resource, :text, null: false
      add :requested_action, :text, null: false
      add :request_context, :map, null: false
      add :authorization_result, :string, null: false
      add :denial_reason, :string
      add :failed_link_index, :integer

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:authorization_decisions, [:chain_hash])
    create index(:authorization_decisions, [:leaf_jti])

    # A denial always has a reason, and only a denial has one or a failed link.
    # The index stays null when no single link is at fault.
    create constraint(:authorization_decisions, :denial_fields_only_when_denied,
             check: """
             (authorization_result = 'accepted' AND denial_reason IS NULL
                AND failed_link_index IS NULL)
             OR (authorization_result = 'denied' AND denial_reason IS NOT NULL)
             """
           )
  end
end
