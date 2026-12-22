defmodule Attenuate.Authorization.DecisionBroadcast do
  @moduledoc """
  Tells subscribers that a decision was recorded, on `Attenuate.PubSub`. The
  message is `:authorization_decision_recorded`, without the decision.
  """

  require Logger

  @topic "authorization_decisions"

  @spec subscribe() :: :ok | {:error, term()}
  def subscribe, do: Phoenix.PubSub.subscribe(pubsub_server(), @topic)

  @doc "A failure is only logged: it must not reach the request being decided."
  @spec announce() :: :ok
  def announce do
    pubsub_server()
    |> Phoenix.PubSub.broadcast(@topic, :authorization_decision_recorded)
    |> log_failure()
  rescue
    error -> log_failure({:error, error})
  catch
    :exit, reason -> log_failure({:error, reason})
  end

  defp log_failure(:ok), do: :ok

  defp log_failure({:error, error}),
    do: Logger.error("decision not announced: #{inspect(error)}")

  defp pubsub_server,
    do: Application.get_env(:attenuate, :pubsub_server, Attenuate.PubSub)
end
