defmodule Attenuate.Tokens.ObservedDelegationLink do
  @moduledoc "A delegated link seen in use. `exp` is in Unix seconds."
  use Ecto.Schema

  @primary_key {:jti, :string, autogenerate: false}

  schema "observed_delegation_links" do
    field :parent_jti, :string
    field :issuer_did, :string
    field :audience_did, :string
    field :caveats, {:array, :map}
    field :exp, :integer
    field :first_seen_at, :utc_datetime_usec
  end
end
