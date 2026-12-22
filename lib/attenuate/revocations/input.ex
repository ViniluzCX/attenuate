defmodule Attenuate.Revocations.Input do
  @moduledoc "The params of a revocation."

  use Attenuate.PipelineInput

  alias Attenuate.{Storable, StrictInteger}

  @type t :: %__MODULE__{}

  @required_fields [:jti, :revoked_by_did, :revocation_reason]
  @max_safe_integer 9_007_199_254_740_991
  # The width of the column.
  @max_reason_length 255

  embedded_schema do
    field :jti, :string
    field :revoked_by_did, :string
    field :revocation_reason, :string
    field :expires_at, StrictInteger
  end

  def changeset(params) do
    %__MODULE__{}
    |> cast(params, [:expires_at | @required_fields], empty_values: [])
    |> validate_required(@required_fields)
    |> validate_change(:jti, &validate_link_id/2)
    |> validate_length(:revocation_reason, min: 1, max: @max_reason_length)
    |> validate_number(:expires_at,
      greater_than: 0,
      less_than_or_equal_to: @max_safe_integer
    )
    |> Storable.validate_storable([:revoked_by_did, :revocation_reason])
  end

  defp validate_link_id(field, jti) do
    case link_id?(jti) do
      true -> []
      false -> [{field, "is not a link id"}]
    end
  end

  # 16 bytes in base64url, canonical (section 4 of the spec).
  defp link_id?(jti) do
    case Base.url_decode64(jti, padding: false) do
      {:ok, <<bytes::binary-size(16)>>} -> Base.url_encode64(bytes, padding: false) == jti
      _ -> false
    end
  end
end
