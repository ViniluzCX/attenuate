defmodule Attenuate.Revocations.RevokedAmong do
  @moduledoc "Which links of a list are revoked, from the cache and Postgres."

  alias Attenuate.Revocations.Cache
  alias Attenuate.Revocations.Queries.RevokedJtisAmong

  require Logger

  @spec call([String.t()]) :: {:ok, [String.t()]} | :unavailable
  def call([]), do: {:ok, []}

  def call(jtis) do
    jtis
    |> read_cached_revocations()
    |> complete_from_postgres(jtis)
  end

  defp read_cached_revocations(jtis), do: Cache.get_many(jtis)

  # The cache answered: only its misses are left to confirm. It did not: every
  # link has to be looked up.
  defp complete_from_postgres({:ok, values}, jtis),
    do: confirm_cache_misses_in_postgres(jtis, values)

  defp complete_from_postgres({:error, error}, jtis),
    do: look_up_without_cache(jtis, error)

  defp confirm_cache_misses_in_postgres(jtis, values) do
    {hits, misses} =
      jtis |> Enum.zip(values) |> Enum.split_with(fn {_jti, value} -> value != nil end)

    cached = Enum.map(hits, &elem(&1, 0))

    case revoked_jtis_in_postgres(Enum.map(misses, &elem(&1, 0))) do
      {:ok, stored} -> {:ok, cached ++ stored}
      # Postgres is out and the cache answered: its answer stands.
      :unavailable -> {:ok, cached}
    end
  end

  defp look_up_without_cache(jtis, error) do
    Logger.warning("revocation cache unavailable: #{Exception.message(error)}")
    revoked_jtis_in_postgres(jtis)
  end

  defp revoked_jtis_in_postgres([]), do: {:ok, []}

  defp revoked_jtis_in_postgres(jtis) do
    {:ok, RevokedJtisAmong.call(jtis)}
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.error("revocation store unavailable: #{Exception.message(error)}")
      :unavailable
  end
end
