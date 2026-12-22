defmodule Attenuate.Revocations.RevokedAmong do
  @moduledoc "Which links of a list are revoked, from the cache and Postgres."

  alias Attenuate.Revocations.Cache
  alias Attenuate.Revocations.Queries.RevokedJtisAmong

  require Logger

  @spec call([String.t()]) :: {:ok, [String.t()]} | :unavailable
  def call([]), do: {:ok, []}

  def call(jtis) do
    case Cache.get_many(jtis) do
      {:ok, values} -> confirm_misses(jtis, values)
      {:error, error} -> fall_back(jtis, error)
    end
  end

  defp confirm_misses(jtis, values) do
    {hits, misses} =
      jtis |> Enum.zip(values) |> Enum.split_with(fn {_jti, value} -> value != nil end)

    cached = Enum.map(hits, &elem(&1, 0))

    case stored_among(Enum.map(misses, &elem(&1, 0))) do
      {:ok, stored} -> {:ok, cached ++ stored}
      # Postgres is out and the cache answered: its answer stands.
      :unavailable -> {:ok, cached}
    end
  end

  defp fall_back(jtis, error) do
    Logger.warning("revocation cache unavailable: #{Exception.message(error)}")
    stored_among(jtis)
  end

  defp stored_among([]), do: {:ok, []}

  defp stored_among(jtis) do
    {:ok, RevokedJtisAmong.call(jtis)}
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.error("revocation store unavailable: #{Exception.message(error)}")
      :unavailable
  end
end
