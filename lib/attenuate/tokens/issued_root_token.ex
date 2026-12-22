defmodule Attenuate.Tokens.IssuedRootToken do
  @moduledoc "A root token issued by the server. `nbf` and `exp` are Unix seconds."
  use Ecto.Schema

  alias Attenuate.Identities.Identity

  @type t :: %__MODULE__{}

  @primary_key {:jti, :string, autogenerate: false}

  @foreign_key_type :binary_id

  schema "issued_root_tokens" do
    belongs_to :issuer, Identity
    belongs_to :audience, Identity

    field :capabilities, {:array, :map}
    field :nbf, :integer
    field :exp, :integer

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
