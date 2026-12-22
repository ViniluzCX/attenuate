defmodule Attenuate.Identities.IdentitySigningKey do
  @moduledoc "An Ed25519 public key of an identity."
  use Ecto.Schema

  schema "identity_signing_keys" do
    belongs_to :identity, Attenuate.Identities.Identity

    field :kid, :string
    field :public_key, :binary
    field :key_status, Ecto.Enum, values: [:active, :rotated, :revoked], default: :active

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
