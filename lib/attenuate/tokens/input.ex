defmodule Attenuate.Tokens.Input do
  @moduledoc """
  The params of the issuance of a root token: their shape and types. The
  validity window is checked by `Attenuate.Tokens.Steps.BuildIssuance`.
  """

  use Attenuate.PipelineInput

  alias Attenuate.{Storable, StrictInteger}

  @type t :: %__MODULE__{}

  @required_fields [:audience_did, :capabilities, :expires_at]

  embedded_schema do
    field :audience_did, :string
    # Any list: what is in it is for the strict parser of the core to judge.
    field :capabilities, {:array, :any}
    field :expires_at, StrictInteger
    field :not_before, StrictInteger
  end

  def changeset(params) do
    %__MODULE__{}
    |> cast(params, [:not_before | @required_fields], empty_values: [])
    |> validate_required(@required_fields)
    |> refuse_null_not_before()
    |> Storable.validate_storable([:audience_did, :capabilities])
  end

  # Absent means now; an explicit null is a mistake of the caller.
  defp refuse_null_not_before(%{params: %{"not_before" => nil}} = changeset),
    do: add_error(changeset, :not_before, "must be an integer")

  defp refuse_null_not_before(changeset), do: changeset
end
