defmodule Attenuate.Storable do
  @moduledoc "Whether request data can be written to Postgres, which stores no NUL character."

  @spec storable?(term()) :: boolean()
  def storable?(text) when is_binary(text), do: not String.contains?(text, <<0>>)
  def storable?(list) when is_list(list), do: Enum.all?(list, &storable?/1)

  def storable?(map) when is_map(map),
    do: Enum.all?(map, fn {key, value} -> storable?(key) and storable?(value) end)

  def storable?(_other), do: true
end
