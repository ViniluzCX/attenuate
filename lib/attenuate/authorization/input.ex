defmodule Attenuate.Authorization.Input do
  @moduledoc "The params of an authorization request."

  use Attenuate.PipelineInput

  alias Attenuate.Storable

  @type t :: %__MODULE__{}

  @required_fields [:token, :requested_resource, :requested_action, :request_context]

  embedded_schema do
    field :token, :string
    field :requested_resource, :string
    field :requested_action, :string
    field :request_context, :map
  end

  # An empty token is a request: verification denies it as malformed.
  def changeset(params) do
    %__MODULE__{}
    |> cast(params, @required_fields, empty_values: [])
    |> validate_required(@required_fields)
    |> Storable.validate_storable([:requested_resource, :requested_action, :request_context])
  end
end
