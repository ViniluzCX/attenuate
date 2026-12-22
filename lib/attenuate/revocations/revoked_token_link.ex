defmodule Attenuate.Revocations.RevokedTokenLink do
  @moduledoc "The revocation of a link and, with it, of everything delegated from it."
  use Ecto.Schema

  @type t :: %__MODULE__{}

  @primary_key {:jti, :string, autogenerate: false}

  @foreign_key_type :binary_id

  schema "revoked_token_links" do
    belongs_to :revoked_by_identity, Attenuate.Identities.Identity

    field :revocation_reason, :string

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
