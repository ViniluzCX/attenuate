defmodule Attenuate.Tokens.ObservedDelegationLink do
  @moduledoc """
  A delegated link seen in use. `exp` is in Unix seconds and each of the
  `capabilities` has `"with"`, `"can"` and `"caveats"`.

  Its `jti` is chosen by whoever signed it, so `parent_jti` links may form a
  cycle.
  """
  use Ecto.Schema

  @type t :: %__MODULE__{}

  @primary_key {:jti, :string, autogenerate: false}

  schema "observed_delegation_links" do
    field :parent_jti, :string
    field :issuer_did, :string
    field :audience_did, :string
    field :capabilities, {:array, :map}
    field :exp, :integer
    field :first_seen_at, :utc_datetime_usec
  end
end
