defmodule Attenuate.Identities.Identity do
  @moduledoc "A participant of the chains: issuer, user or service."
  use Ecto.Schema

  @type t :: %__MODULE__{}

  @primary_key {:id, :binary_id, autogenerate: false, read_after_writes: true}

  schema "identities" do
    field :did, :string
    field :display_name, :string
    field :identity_type, Ecto.Enum, values: [:issuer, :user, :service]

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
