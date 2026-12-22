defmodule Attenuate.Storable do
  @moduledoc "Whether request data can be written to Postgres, which stores no NUL character."

  @spec storable?(term()) :: boolean()
  def storable?(text) when is_binary(text), do: not String.contains?(text, <<0>>)
  def storable?(list) when is_list(list), do: Enum.all?(list, &storable?/1)

  def storable?(map) when is_map(map),
    do: Enum.all?(map, fn {key, value} -> storable?(key) and storable?(value) end)

  def storable?(_other), do: true

  @doc "Adds an error to each of `fields` that changes to something not storable."
  @spec validate_storable(Ecto.Changeset.t(), [atom()]) :: Ecto.Changeset.t()
  def validate_storable(changeset, fields),
    do:
      Enum.reduce(
        fields,
        changeset,
        &Ecto.Changeset.validate_change(&2, &1, fn field, value ->
          case storable?(value) do
            true -> []
            false -> [{field, "has a NUL character"}]
          end
        end)
      )
end
