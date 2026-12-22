defmodule Attenuate.Authorization.AuthorizationDecision do
  @moduledoc "One decision of the server, kept for audit."
  use Ecto.Schema

  @type t :: %__MODULE__{}

  @primary_key {:id, :binary_id, autogenerate: false, read_after_writes: true}

  schema "authorization_decisions" do
    field :chain_hash, :string
    field :leaf_jti, :string
    field :requested_resource, :string
    field :requested_action, :string
    field :request_context, :map
    field :authorization_result, Ecto.Enum, values: [:accepted, :denied]
    field :denial_reason, :string
    field :failed_link_index, :integer
    field :verified_chain, {:array, :map}

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
